// bezel-sync.mjs — pure helpers for tools/sync-bezels.mjs (no network, no fs).
// Everything here is unit-tested in tools/test/bezel-sync.test.mjs.

/** Direct-download CDN host used by the Apple Design Resources page. */
export const RESOURCES_URL = 'https://developer.apple.com/design/resources/';

/**
 * Device classes that rocket's DISPLAY_FOR table already maps to App Store
 * Connect display types (see _shared/rocket/rocket.mjs):
 *   /iphone/→APP_IPHONE_65, /ipad/→APP_IPAD_PRO_3GEN_129,
 *   /(mac|desktop)/→APP_DESKTOP, /tv/→APP_APPLE_TV,
 *   /ultra/→APP_WATCH_ULTRA, /watch/→APP_WATCH_SERIES_10.
 * Any source classified outside this set gets a TODO in the sync summary —
 * a human confirms the ASC enum before rocket learns the new class.
 */
export const ROCKET_COVERED_CLASSES = new Set(['iphone', 'ipad', 'mac', 'tv', 'watch']);

/**
 * Generated slug → hand-tuned slug for devices that are physically the same
 * but named differently by Apple vs. Monkr's existing third-party art.
 * Used only for collision (overlap) detection.
 */
export const SLUG_ALIASES = {
	'iphone-air': 'iphone-17-air' // Apple says "iPhone Air"; Monkr shipped it as iPhone 17 Air
};

/**
 * Segments Apple uses for a *state* of the same device rather than a colour:
 * a foldable ships open/closed art, and some bezels ship a rear view. They can
 * appear in any position in the " - " separated filename, so they are pulled
 * out and appended to the MODEL name — `iPhone Duo - Black - Unfolded` and
 * `iPhone Duo - Unfolded - Black` both yield model "iPhone Duo Unfolded",
 * colour "Black". Without this the trailing form produces a device whose
 * colour is called "Unfolded" and whose two states collide on one slug.
 */
export const STATE_SEGMENTS = new Set([
	'open', 'closed', 'folded', 'unfolded', 'front', 'back', 'inner', 'outer', 'cover'
]);

/**
 * Does this source name describe a folding device? Used only to raise a TODO:
 * a foldable still classifies as `iphone`, so nothing else in the pipeline
 * would notice that one DeviceMeta entry cannot express two screens.
 */
export function isFoldable(name) {
	return /\b(fold(able|s)?|flip|duo)\b/i.test(String(name).replace(/[-_]/g, ' '));
}

/**
 * App Store Connect screenshot sizes, per device class, portrait.
 *
 * NOT authoritative — rocket's `_shared/screenshots/lib/display-types.mjs`
 * is, and it is what actually gates uploads. This copy exists so a sync run
 * can answer one question locally: does this frame's cutout correspond to a
 * screenshot slot Apple accepts today? A frame that matches nothing is either
 * a new form factor (a foldable's inner display) or a resolution Apple has
 * added, and in both cases a human must map it before rocket ships anything
 * through it. Class-level coverage (ROCKET_COVERED_CLASSES) cannot catch that
 * — every iPhone passes it, including one with a screen no slot accepts.
 */
export const ASC_SCREENSHOT_SIZES = {
	iphone: [[1320, 2868], [1290, 2796], [1284, 2778], [1242, 2688], [1206, 2622],
		[1179, 2556], [1170, 2532], [1125, 2436], [1242, 2208], [750, 1334]],
	ipad: [[2064, 2752], [2048, 2732], [1668, 2388], [1640, 2360], [1488, 2266],
		[1668, 2224], [1536, 2048]],
	watch: [[410, 502], [416, 496], [396, 484], [368, 448], [312, 390]],
	tv: [[1920, 1080], [3840, 2160]],
	mac: [[1280, 800], [1440, 900], [2560, 1600], [2880, 1800]]
};

/**
 * Closest ASC screenshot size for a measured cutout, in either orientation.
 * Cutouts are not always the screenshot size — Apple's Ultra bezel opening is
 * the 410x502 screenshot plus ~6px of flat glass per side (2.4%) — so the fit
 * is proportional. `scale` is per-axis on purpose: DeviceFrame fills the
 * opening with `object-cover`, so when x and y differ the screenshot is scaled
 * to the LARGER axis and the excess on the other one is cropped away. Content
 * near those edges silently leaves the frame — worth knowing before it becomes
 * a store asset.
 * @returns {{size: [number,number], scale: {x: number, y: number},
 *            drift: number, anisotropy: number}|null}
 *   null when nothing is within `tol` on both axes.
 */
export function ascFitForCutout(deviceClass, w, h, { tol = 0.05 } = {}) {
	const sizes = ASC_SCREENSHOT_SIZES[deviceClass];
	if (!sizes || !w || !h) return null;
	const r4 = (v) => Math.round(v * 10000) / 10000;
	let best = null;
	for (const [sw, sh] of sizes) {
		for (const [a, b] of [[sw, sh], [sh, sw]]) {
			const dx = Math.abs(w - a) / a, dy = Math.abs(h - b) / b;
			const drift = Math.max(dx, dy);
			if (drift > tol) continue;
			const sx = w / a, sy = h / b;
			if (!best || drift < best.drift) {
				best = {
					size: [sw, sh],
					scale: { x: r4(sx), y: r4(sy) },
					drift: r4(drift),
					anisotropy: r4(Math.abs(sx - sy) / Math.min(sx, sy))
				};
			}
		}
	}
	return best;
}

/** Above this, `object-cover` crops a visible strip off the screenshot. */
export const ASC_FIT_ANISOTROPY_MAX = 0.005;

/** Decode the handful of HTML entities Apple's page uses in headings. */
export function decodeEntities(s) {
	return s
		.replace(/&nbsp;/g, ' ')
		.replace(/&quot;/g, '"')
		.replace(/&#x?([0-9a-f]+);/gi, (_, n) =>
			String.fromCodePoint(parseInt(n, _.startsWith('&#x') ? 16 : 10)))
		.replace(/&amp;/g, '&') // last, so `&amp;quot;` decodes once to `&quot;`
		.replace(/\s+/g, ' ')
		.trim();
}

/**
 * Parse the Apple Design Resources page HTML for product-bezel downloads.
 * Bezel DMGs are anchors whose href filename starts with "Bezel-"; the
 * human-readable name is the closest preceding <h5> heading.
 * @returns {Array<{file: string, name: string, url: string}>} sorted by file
 */
export function parseBezelLinks(html) {
	const out = new Map();
	const re = /<a\s+[^>]*href="([^"]+\/(Bezel-[^"/]+\.dmg))"/g;
	let m;
	while ((m = re.exec(html))) {
		const [, url, file] = m;
		// closest preceding <h5> = display name; fall back to the filename
		const before = html.slice(0, m.index);
		const h5 = [...before.matchAll(/<h5[^>]*>([^<]+)<\/h5>/g)].pop();
		const name = h5
			? decodeEntities(h5[1])
			: decodeURIComponent(file)
					.replace(/^Bezel-/, '')
					.replace(/\.dmg$/, '')
					.replace(/-/g, ' ');
		out.set(file, { file: decodeURIComponent(file), name, url });
	}
	return [...out.values()].sort((a, b) => a.file.localeCompare(b.file));
}

/**
 * Classify a bezel source by its DMG filename (or any device-ish name).
 * @returns {'iphone'|'ipad'|'mac'|'display'|'tv'|'watch'|'unknown'}
 */
export function classifyDevice(name) {
	const n = name.toLowerCase();
	if (/watch/.test(n)) return 'watch';
	if (/iphone/.test(n)) return 'iphone';
	if (/ipad/.test(n)) return 'ipad';
	if (/\bmac|imac|macbook/.test(n)) return 'mac';
	if (/display/.test(n)) return 'display';
	if (/\btv\b|apple-tv|appletv/.test(n)) return 'tv';
	return 'unknown';
}

/** Registry defaults per device class (DeviceMeta category / notch). */
export function classDefaults(deviceClass) {
	switch (deviceClass) {
		case 'iphone': return { category: 'phone', notch: 'dynamic-island' };
		case 'ipad': return { category: 'tablet', notch: 'none' };
		case 'mac': return { category: 'laptop', notch: 'none' };
		case 'display': return { category: 'other', notch: 'none' }; // standalone displays → "Misc" tab
		case 'tv': return { category: 'tv', notch: 'none' };
		case 'watch': return { category: 'watch', notch: 'none' };
		default: return { category: 'laptop', notch: 'none' };
	}
}

/**
 * Slugify a model or color name following Monkr's existing conventions:
 *   iPad Pro (M5) 13"  → ipad-pro-m5-13
 *   iMac M4 24-inch    → imac-m4-24
 *   Apple Watch S11 46mm → apple-watch-s11-46mm
 *   Space Black        → space-black
 */
export function slugify(s) {
	return s
		.toLowerCase()
		.replace(/(\d+)-inch\b/g, '$1')
		.replace(/["″”']/g, '')
		.replace(/[^a-z0-9]+/g, '-')
		.replace(/^-+|-+$/g, '');
}

/**
 * Parse PNG variant names from one bezel DMG into {model, color, orientation}.
 * Handles the layouts Apple has shipped so far:
 *   iPhone: PNG/<Model>/<Model> - <Color> - <Portrait|Landscape>.png
 *   iPad:   PNG/<Model> - <Color> - <Portrait|Landscape>.png
 *   Watch:  PNG/<Band>/<Model> - <size>mm - <Case + Band variant>.png
 *   iMac:   PNG/<Model> <Color>.png      (no " - " separators)
 *   Fold:   PNG/<Model> - <Color> - <Inner|Outer> <Open|Closed> [<Orient>].png
 * Rules, in order:
 *   • stem = filename minus .png; pop a trailing Portrait/Landscape segment
 *   • pull out any STATE_SEGMENTS (open/closed/front/…) — they name a state
 *     of the device, not a colour, and are appended to the model name. Apple
 *     packs them either as their own segment ("… - Open - Black") or as words
 *     inside the final segment together with the orientation
 *     ("… - Night Sky - Inner Open Portrait"), so both forms are handled.
 *   • ≥2 " - " segments → color = last segment, model = the rest joined
 *   • 1 segment → model = longest common prefix across the group's stems,
 *     color = remainder (single-file groups → color "Standard")
 * @param {string[]} relPaths paths relative to the DMG's PNG/ folder
 * @returns {Array<{rel: string, model: string, color: string, orientation: 'portrait'|'landscape'|null}>}
 */
export function parseVariants(relPaths) {
	const entries = relPaths
		.filter((p) => p.toLowerCase().endsWith('.png'))
		.map((rel) => {
			const stem = rel.split('/').pop().replace(/\.png$/i, '');
			let segs = stem.split(' - ').map((s) => s.trim());
			let orientation = null;
			const isOrient = (w) => w === 'portrait' || w === 'landscape';
			// The final segment may be a bare orientation ("Portrait"), or a run
			// of state words optionally ending in one ("Inner Open Portrait").
			// Consume it only when EVERY remaining word is a state word —
			// otherwise it is a colour and must be left alone ("Black + Ocean
			// Band Black" contains no state words and stays the colour).
			const tailWords = segs[segs.length - 1]?.split(/\s+/).filter(Boolean) ?? [];
			const tailLower = tailWords.map((w) => w.toLowerCase());
			let tailStates = [];
			if (tailLower.length && isOrient(tailLower[tailLower.length - 1])) {
				const rest = tailLower.slice(0, -1);
				if (rest.every((w) => STATE_SEGMENTS.has(w))) {
					orientation = tailLower[tailLower.length - 1];
					tailStates = tailWords.slice(0, -1);
					segs.pop();
				}
			} else if (tailLower.length && tailLower.every((w) => STATE_SEGMENTS.has(w))) {
				tailStates = tailWords;
				segs.pop();
			}
			// Whole-segment state form ("… - Open - Black"). Never strip the only
			// segment left — a file named just "Open.png" has no model to attach
			// it to.
			const states = segs.filter((g) => STATE_SEGMENTS.has(g.toLowerCase()));
			if (states.length && states.length < segs.length) {
				segs = segs.filter((g) => !STATE_SEGMENTS.has(g.toLowerCase()));
			} else {
				states.length = 0;
			}
			// If consuming the tail left nothing but the model, put it back as
			// the colour so a single-colour fold set still groups sanely.
			if (!segs.length) { segs = [stem]; tailStates = []; }
			return { rel, stem, segs, orientation, states: [...states, ...tailStates] };
		});
	// longest common prefix of single-segment stems (per parent dir group)
	const singles = entries.filter((e) => e.segs.length === 1);
	let lcp = '';
	if (singles.length > 1) {
		lcp = singles[0].segs[0];
		for (const e of singles.slice(1)) {
			const s = e.segs[0];
			let i = 0;
			while (i < lcp.length && i < s.length && lcp[i] === s[i]) i++;
			lcp = lcp.slice(0, i);
		}
		lcp = lcp.replace(/\S*$/, ''); // cut back to a word boundary
	}
	return entries.map(({ rel, segs, orientation, states }) => {
		let model, color;
		if (segs.length >= 2) {
			color = segs[segs.length - 1];
			model = segs.slice(0, -1).join(' ');
		} else if (lcp && segs[0].startsWith(lcp) && segs[0].length > lcp.length) {
			model = lcp.trim();
			color = segs[0].slice(lcp.length).trim();
		} else {
			model = segs[0];
			color = 'Standard';
		}
		if (states.length) model = `${model} ${states.join(' ')}`;
		return { rel, model, color, orientation };
	});
}

/**
 * Group parsed variants by model slug, preferring portrait art when a
 * model+color exists in both orientations.
 * @returns {Map<string, {model: string, colors: Map<string, {color: string, rel: string}>}>}
 */
export function groupVariants(variants) {
	const models = new Map();
	for (const v of variants) {
		const mSlug = slugify(v.model);
		const cSlug = slugify(v.color);
		if (!models.has(mSlug)) models.set(mSlug, { model: v.model, colors: new Map() });
		const g = models.get(mSlug).colors;
		const prev = g.get(cSlug);
		// portrait wins; otherwise first occurrence wins
		if (!prev || (v.orientation === 'portrait' && prev.orientation !== 'portrait')) {
			g.set(cSlug, { color: v.color, rel: v.rel, orientation: v.orientation });
		}
	}
	return models;
}

/**
 * Diff the manifest against the freshly discovered source list.
 * Sources are keyed by DMG filename; Apple revs assets by renaming the file
 * (the year / chip suffix in the name is the version marker), so a rename
 * shows up as one `added` + one `removed`. `updated` covers a URL change for
 * the same filename (e.g. CDN path move).
 */
export function diffManifest(manifest, discovered) {
	const sources = manifest?.sources ?? {};
	const added = [], updated = [], unchanged = [];
	const seen = new Set();
	for (const d of discovered) {
		seen.add(d.file);
		const known = sources[d.file];
		if (!known) added.push(d);
		else if (known.url !== d.url) updated.push(d);
		else unchanged.push(d);
	}
	const removed = Object.keys(sources).filter((f) => !seen.has(f));
	return { added, updated, unchanged, removed };
}

/**
 * Build the display.svg mask for a measured cutout: a rounded rect honouring
 * per-corner radii (square corners emit straight joins). `fallbackRect` is
 * used when the cutout was flagged non-rect.
 */
export function maskSVG(w, h, corners = { tl: 0, tr: 0, bl: 0, br: 0 }) {
	const { tl, tr, bl, br } = corners;
	const p = [`M ${tl},0`, `H ${w - tr}`];
	if (tr) p.push(`A ${tr},${tr} 0 0 1 ${w},${tr}`);
	p.push(`V ${h - br}`);
	if (br) p.push(`A ${br},${br} 0 0 1 ${w - br},${h}`);
	p.push(`H ${bl}`);
	if (bl) p.push(`A ${bl},${bl} 0 0 1 0,${h - bl}`);
	p.push(`V ${tl}`);
	if (tl) p.push(`A ${tl},${tl} 0 0 1 ${tl},0`);
	p.push('Z');
	return `<svg width="${w}" height="${h}" viewBox="0 0 ${w} ${h}" fill="none" xmlns="http://www.w3.org/2000/svg">\n<path d="${p.join(' ')}" fill="white"/>\n</svg>\n`;
}

/**
 * Locate the PNG payload in a recursive file listing of a mounted or
 * extracted bezel DMG. Apple's volumes put the art under a top-level `PNG/`
 * folder, but non-hdiutil extractors (7-Zip) can wrap the volume contents in
 * extra directories (volume name, partition name, nested `.app` bundles…),
 * so we search for a path segment literally named "PNG" anywhere in the
 * tree instead of assuming the root layout. Paths are returned relative to
 * that PNG folder — the shape `parseVariants` expects. If no PNG segment
 * exists, every .png in the tree is returned relative to the listing root
 * (matches the old mounted-path fallback). Hidden segments (dot-files,
 * `__MACOSX` resource-fork shadows) are skipped.
 * @param {string[]} paths file paths (slash-separated) relative to the tree root
 * @returns {Array<{rel: string, path: string}>} rel = payload-relative, path = input path
 */
export function pngPayload(paths) {
	const visible = paths.filter((p) =>
		p.toLowerCase().endsWith('.png') &&
		!p.split('/').some((s) => s.startsWith('.') || s === '__MACOSX'));
	const under = [];
	for (const path of visible) {
		const segs = path.split('/');
		const i = segs.findIndex((s) => s.toUpperCase() === 'PNG');
		if (i >= 0 && i < segs.length - 1) under.push({ rel: segs.slice(i + 1).join('/'), path });
	}
	return under.length ? under : visible.map((path) => ({ rel: path, path }));
}

/** Extract a year ("…-2025.dmg") from a DMG filename, else null. */
export function yearFromFile(file) {
	const m = file.match(/-(20\d\d)\.dmg$/i);
	return m ? Number(m[1]) : null;
}

/**
 * Build a DeviceMeta registry entry from a measured model group.
 * screenTop/screenLeft are exact cutout-origin percentages (Apple does not
 * center every screen — iMac/MacBook stands sit below it).
 */
export function buildEntry({ modelSlug, modelName, deviceClass, year, measurement, colors }) {
	const { category, notch } = classDefaults(deviceClass);
	const m = measurement;
	const pct = (v, total) => Math.round((v / total) * 100000) / 1000;
	return {
		id: modelSlug,
		name: modelName,
		category,
		brand: 'Apple',
		slug: modelSlug,
		pngW: m.pngW,
		pngH: m.pngH,
		svgW: m.cutout.w,
		svgH: m.cutout.h,
		year,
		screenTop: pct(m.cutout.y, m.pngH),
		screenLeft: pct(m.cutout.x, m.pngW),
		notch,
		colors: colors.map(({ slug, name }) => ({ id: slug, name, slug }))
	};
}

/** Tokenize a slug/filename for the overlap report's fuzzy matching. */
function tokens(s) {
	return new Set(
		slugify(s.replace(/\.dmg$/i, '').replace(/^bezel-/i, ''))
			.split('-')
			.filter((t) => t && !/^20\d\d$/.test(t))
	);
}

/**
 * Overlap report: which existing hand-tuned Monkr devices have an official
 * Apple bezel source available? Class must match; score = shared name tokens.
 */
export function overlapReport(handTunedSlugs, discovered) {
	const rows = [];
	for (const slug of handTunedSlugs) {
		if (slug === '_css') continue;
		const cls = classifyDevice(slug);
		if (cls === 'unknown') continue;
		const st = tokens(slug);
		const candidates = discovered
			.filter((d) => classifyDevice(d.file) === cls)
			.map((d) => {
				const dt = tokens(d.file);
				let score = 0;
				for (const t of st) if (dt.has(t)) score++;
				return { file: d.file, score };
			})
			.filter((c) => c.score > 0)
			.sort((a, b) => b.score - a.score);
		if (candidates.length) rows.push({ slug, sources: candidates.map((c) => c.file) });
	}
	return rows;
}
