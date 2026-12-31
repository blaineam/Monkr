import { toPng, toBlob } from 'html-to-image';
import { FFmpeg } from '@ffmpeg/ffmpeg';
import { fetchFile } from '@ffmpeg/util';
import { exportFilter } from './capture-filter';

export interface AnimationKeyframe {
	/** Time in ms from start */
	time: number;
	/** Property values at this keyframe */
	props: Record<string, number>;
	/** How the value travels from the previous keyframe to this one. Default: in-out. */
	ease?: Ease;
}

/** `out` starts fast and settles; `back` overshoots a little and settles; `hold` jumps at the keyframe. */
export type Ease = 'in-out' | 'out' | 'back' | 'linear' | 'hold';

export interface AnimationTrack {
	/** Target object ID or 'camera' */
	targetId: string;
	/** Property name (e.g. 'rotation', 'x', 'y', 'scale', 'tiltX', 'tiltY') */
	property: string;
	keyframes: AnimationKeyframe[];
}

export type AnimationPreset = {
	id: string;
	name: string;
	description: string;
	duration: number;
	/** Generates tracks for the given object IDs */
	createTracks: (objectIds: string[]) => AnimationTrack[];
};

/** Linear interpolation between keyframes */
function lerp(a: number, b: number, t: number): number {
	return a + (b - a) * t;
}

/** Ease in-out cubic */
function easeInOut(t: number): number {
	return t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2;
}

const EASES: Record<Ease, (t: number) => number> = {
	'in-out': easeInOut,
	out: (t) => 1 - Math.pow(1 - t, 3),
	back: (t) => 1 + 2.2 * Math.pow(t - 1, 3) + 1.2 * Math.pow(t - 1, 2),
	linear: (t) => t,
	hold: (t) => (t < 1 ? 0 : 1)
};

/** Get interpolated value at time t for a track */
export function getValueAtTime(track: AnimationTrack, time: number): number | undefined {
	const kfs = track.keyframes;
	if (kfs.length === 0) return undefined;
	if (kfs.length === 1) return kfs[0].props[track.property];
	if (time <= kfs[0].time) return kfs[0].props[track.property];
	if (time >= kfs[kfs.length - 1].time) return kfs[kfs.length - 1].props[track.property];

	for (let i = 0; i < kfs.length - 1; i++) {
		if (time >= kfs[i].time && time <= kfs[i + 1].time) {
			const t = (time - kfs[i].time) / (kfs[i + 1].time - kfs[i].time);
			const a = kfs[i].props[track.property] ?? 0;
			const b = kfs[i + 1].props[track.property] ?? 0;
			return lerp(a, b, EASES[kfs[i + 1].ease ?? 'in-out'](t));
		}
	}
	return kfs[kfs.length - 1].props[track.property];
}

/** Built-in animation presets */
export const animationPresets: AnimationPreset[] = [
	{
		id: 'spin-360',
		name: 'Full Spin',
		description: 'Rotate device 360 degrees',
		duration: 2000,
		createTracks: (ids) =>
			ids.map((id) => ({
				targetId: id,
				property: 'rotation',
				keyframes: [
					{ time: 0, props: { rotation: 0 } },
					{ time: 2000, props: { rotation: 360 } }
				]
			}))
	},
	{
		id: 'rock',
		name: 'Rock',
		description: 'Gentle rocking motion',
		duration: 2000,
		createTracks: (ids) =>
			ids.map((id) => ({
				targetId: id,
				property: 'rotation',
				keyframes: [
					{ time: 0, props: { rotation: -8 } },
					{ time: 500, props: { rotation: 8 } },
					{ time: 1000, props: { rotation: -8 } },
					{ time: 1500, props: { rotation: 8 } },
					{ time: 2000, props: { rotation: -8 } }
				]
			}))
	},
	{
		id: 'tilt-showcase',
		name: 'Tilt Showcase',
		description: '3D tilt to show depth',
		duration: 3000,
		createTracks: (ids) =>
			ids.flatMap((id) => [
				{
					targetId: id,
					property: 'tiltY',
					keyframes: [
						{ time: 0, props: { tiltY: -20 } },
						{ time: 1500, props: { tiltY: 20 } },
						{ time: 3000, props: { tiltY: -20 } }
					]
				},
				{
					targetId: id,
					property: 'tiltX',
					keyframes: [
						{ time: 0, props: { tiltX: 5 } },
						{ time: 750, props: { tiltX: -5 } },
						{ time: 1500, props: { tiltX: 5 } },
						{ time: 2250, props: { tiltX: -5 } },
						{ time: 3000, props: { tiltX: 5 } }
					]
				}
			])
	},
	{
		id: 'float',
		name: 'Float',
		description: 'Gentle floating up and down',
		duration: 2500,
		createTracks: (ids) =>
			ids.map((id) => ({
				targetId: id,
				property: 'y',
				keyframes: [
					{ time: 0, props: { y: 48 } },
					{ time: 1250, props: { y: 52 } },
					{ time: 2500, props: { y: 48 } }
				]
			}))
	},
	{
		id: 'zoom-in-out',
		name: 'Zoom Pulse',
		description: 'Scale up and back down',
		duration: 2000,
		createTracks: (ids) =>
			ids.map((id) => ({
				targetId: id,
				property: 'scale',
				keyframes: [
					{ time: 0, props: { scale: 1 } },
					{ time: 1000, props: { scale: 1.15 } },
					{ time: 2000, props: { scale: 1 } }
				]
			}))
	},
	{
		id: 'rise',
		name: 'Rise',
		description: 'Rise up from below the frame',
		duration: 1500,
		createTracks: (ids) =>
			ids.map((id) => ({
				targetId: id,
				property: 'y',
				keyframes: [
					{ time: 0, props: { y: 130 } },
					{ time: 1500, props: { y: 50 } }
				]
			}))
	},
	{
		id: 'slide-in',
		name: 'Slide In',
		description: 'Slide from right to center',
		duration: 1500,
		createTracks: (ids) =>
			ids.map((id) => ({
				targetId: id,
				property: 'x',
				keyframes: [
					{ time: 0, props: { x: 120 } },
					{ time: 1500, props: { x: 50 } }
				]
			}))
	}
];

/** Scale a preset's tracks to a target duration */
export function scaleTracksToduration(tracks: AnimationTrack[], presetDuration: number, targetDuration: number): AnimationTrack[] {
	if (presetDuration === targetDuration || presetDuration <= 0) return tracks;
	const ratio = targetDuration / presetDuration;
	return tracks.map((t) => ({
		...t,
		keyframes: t.keyframes.map((kf) => ({
			...kf,
			time: kf.time * ratio
		}))
	}));
}

/** One step of a chained animation: `preset` plays from `start` to `end` ms. */
export interface SequenceStep {
	preset: string;
	start: number;
	end: number;
}

/**
 * Build tracks for a chain of presets (e.g. Rise, then Float). A step longer
 * than its preset repeats whole cycles rather than stretching one slow cycle,
 * and when a step continues a property an earlier step animated, its values
 * are shifted to start where the earlier step ended, so the chain never jumps.
 */
export function buildSequenceTracks(steps: SequenceStep[], objectIds: string[]): AnimationTrack[] {
	const merged = new Map<string, AnimationTrack>();
	for (const step of [...steps].sort((a, b) => a.start - b.start)) {
		const preset = animationPresets.find((p) => p.id === step.preset);
		if (!preset) throw new Error(`Unknown animation preset: ${step.preset}`);
		const length = step.end - step.start;
		if (length <= 0) throw new Error(`Empty animation step: ${step.preset}@${step.start}:${step.end}`);
		const cycles = Math.max(1, Math.round(length / preset.duration));
		const cycleLength = length / cycles;
		for (let c = 0; c < cycles; c++) {
			const offset = step.start + c * cycleLength;
			const tracks = scaleTracksToduration(preset.createTracks(objectIds), preset.duration, cycleLength);
			for (const track of tracks) {
				const key = `${track.targetId}\u0000${track.property}`;
				const prev = merged.get(key);
				const prevLast = prev?.keyframes[prev.keyframes.length - 1]?.props[track.property];
				const first = track.keyframes[0]?.props[track.property];
				const shift = prevLast !== undefined && first !== undefined ? prevLast - first : 0;
				const keyframes = track.keyframes.map((kf) => ({
					time: kf.time + offset,
					props: { [track.property]: (kf.props[track.property] ?? 0) + shift }
				}));
				if (prev) prev.keyframes.push(...keyframes);
				else merged.set(key, { ...track, keyframes });
			}
		}
	}
	for (const track of merged.values()) track.keyframes.sort((a, b) => a.time - b.time);
	return [...merged.values()];
}

/** One device's own movement, as written in a tracks file: values are absolute (canvas %, degrees, scale). */
export interface CustomTrack {
	/** The device: its place in the project's list (0 is the first) or its id. */
	object: number | string;
	property: string;
	keyframes: Array<{ time: number; value: number; ease?: Ease }>;
}

/** Turn a tracks file into animation tracks, refusing anything that would silently do nothing. */
export function buildCustomTracks(custom: CustomTrack[], objectIds: string[]): AnimationTrack[] {
	return custom.map((c) => {
		const targetId = typeof c.object === 'number' ? objectIds[c.object] : objectIds.find((id) => id === c.object);
		if (!targetId) throw new Error(`Tracks: no device ${JSON.stringify(c.object)} in this project`);
		if (!(c.property in PROPERTY_REST)) throw new Error(`Tracks: unknown property "${c.property}"`);
		if (!Array.isArray(c.keyframes) || !c.keyframes.length) throw new Error(`Tracks: ${c.property} has no keyframes`);
		const keyframes = c.keyframes.map((k) => {
			if (!Number.isFinite(k.time) || !Number.isFinite(k.value)) throw new Error(`Tracks: ${c.property} needs a time and a value`);
			if (k.ease && !(k.ease in EASES)) throw new Error(`Tracks: unknown ease "${k.ease}"`);
			return { time: k.time, props: { [c.property]: k.value }, ease: k.ease };
		});
		return { targetId, property: c.property, keyframes: keyframes.sort((a, b) => a.time - b.time) };
	});
}

/** The value each preset treats as "at rest", for applying tracks relative to an object's own pose. */
export const PROPERTY_REST: Record<string, number> = { x: 50, y: 50, rotation: 0, tiltX: 0, tiltY: 0, scale: 1 };

/**
 * Resolve a track value against an object's resting value. Absolute mode (the
 * editor's behaviour) returns the preset value as-is; relative mode treats it
 * as an offset from the preset's rest, so Float bobs around wherever the
 * device already sits instead of snapping it to the canvas centre.
 */
export function resolveTrackValue(property: string, value: number, base: number, relative: boolean): number {
	if (!relative) return value;
	const rest = PROPERTY_REST[property] ?? 0;
	return property === 'scale' ? base * (value / rest) : base + (value - rest);
}

export interface AnimationConfig {
	enabled: boolean;
	duration: number;
	fps: number;
	loop: boolean;
	tracks: AnimationTrack[];
	presetId: string | null;
}

export function createDefaultAnimationConfig(): AnimationConfig {
	return {
		enabled: false,
		duration: 2000,
		fps: 30,
		loop: true,
		tracks: [],
		presetId: null
	};
}

// ─── Frame Capture ────────────────────────────────────────────

const MAX_EXPORT_FPS = 60;

export type AnimResolution = '1080p' | '4k';

const RESOLUTION_CAPS: Record<AnimResolution, { w: number; h: number }> = {
	'1080p': { w: 1920, h: 1080 },
	'4k': { w: 3840, h: 2160 }
};

/**
 * Compute pixelRatio for html-to-image capture, capped to the target resolution.
 */
function computeExportPixelRatio(element: HTMLElement, resolution: AnimResolution = '1080p'): number {
	const w = element.offsetWidth;
	const h = element.offsetHeight;
	if (w <= 0 || h <= 0) return 1;
	const cap = RESOLUTION_CAPS[resolution];
	const scaleW = cap.w / w;
	const scaleH = cap.h / h;
	return Math.min(1, scaleW, scaleH);
}

/**
 * Temporarily remove CSS transform from the canvas element before capture.
 * The canvas uses `transform: scale(viewScale)` to fit the viewport, but
 * html-to-image clones inline styles including that transform — resulting
 * in the content being rendered at a tiny scale in the top-left corner.
 */
export function stripTransformForCapture(element: HTMLElement): () => void {
	const original = element.style.transform;
	const originalOrigin = element.style.transformOrigin;
	element.style.transform = 'none';
	element.style.transformOrigin = '';
	return () => {
		element.style.transform = original;
		element.style.transformOrigin = originalOrigin;
	};
}

/** Convert a fetch-able URL to a base64 data URL */
async function urlToDataUrl(url: string): Promise<string> {
	const resp = await fetch(url);
	const blob = await resp.blob();
	return new Promise((resolve, reject) => {
		const reader = new FileReader();
		reader.onloadend = () => resolve(reader.result as string);
		reader.onerror = reject;
		reader.readAsDataURL(blob);
	});
}

/**
 * Pre-inline all images within a DOM subtree as base64 data URLs.
 * This includes <img> elements, CSS background-image, and CSS mask-image URLs.
 *
 * html-to-image clones the DOM and re-fetches every image source. For mask-image
 * URLs, canvas drawing blocks external URLs entirely (canvas taint security), so
 * masks randomly fail unless we inline them as data URLs first.
 *
 * Returns a cleanup function that restores original sources.
 */
export async function preInlineImages(root: HTMLElement): Promise<() => void> {
	const imgOriginals = new Map<HTMLImageElement, string>();
	// Per-element: map of CSS property name → original value (covers background-image, mask-image, etc.)
	const cssUrlOriginals = new Map<HTMLElement, Map<string, string>>();

	// Shared URL → data-URL cache so identical SVGs/images are only fetched once
	const urlCache = new Map<string, Promise<string>>();
	function cachedDataUrl(url: string): Promise<string> {
		if (!urlCache.has(url)) urlCache.set(url, urlToDataUrl(url));
		return urlCache.get(url)!;
	}

	// Inline <img> src attributes
	const imgs = root.querySelectorAll('img');
	await Promise.all(Array.from(imgs).map(async (img) => {
		const src = img.src;
		if (!src || src.startsWith('data:')) return;
		imgOriginals.set(img, src);
		try {
			img.src = await cachedDataUrl(src);
		} catch {
			// leave original src
		}
	}));

	const CSS_URL_PROPS = [
		'backgroundImage',
		'maskImage',
		'webkitMaskImage',
	] as const;

	// Map from JS camelCase property to CSS property name for setProperty/getPropertyValue
	const CSS_PROP_NAME: Record<string, string> = {
		backgroundImage: 'background-image',
		maskImage: 'mask-image',
		webkitMaskImage: '-webkit-mask-image',
	};

	const allElements = root.querySelectorAll<HTMLElement>('*');
	await Promise.all(Array.from(allElements).map(async (el) => {
		for (const jsProp of CSS_URL_PROPS) {
			const val = el.style.getPropertyValue(CSS_PROP_NAME[jsProp]);
			if (!val || !val.includes('url(')) continue;
			const match = val.match(/url\(["']?([^"')]+)["']?\)/);
			if (!match || !match[1] || match[1].startsWith('data:')) continue;
			const url = match[1];

			if (!cssUrlOriginals.has(el)) cssUrlOriginals.set(el, new Map());
			cssUrlOriginals.get(el)!.set(CSS_PROP_NAME[jsProp], val);

			try {
				const dataUrl = await cachedDataUrl(url);
				el.style.setProperty(CSS_PROP_NAME[jsProp], `url("${dataUrl}")`);
			} catch {
				// leave original
			}
		}
	}));

	// One rAF so the browser decodes freshly set data URLs before html-to-image clones
	await new Promise<void>((r) => requestAnimationFrame(() => r()));

	// img.complete only signals "bytes received" — the pixel decode that makes
	// the image paintable happens later. html-to-image rasterizes the cloned DOM
	// immediately, so any <img> still decoding gets drawn as blank/black in the
	// snapshot (especially on Safari with multi-megapixel screenshots). Await
	// decode() on every <img> so the next capture sees real pixels.
	await Promise.all(Array.from(imgs).map((img) =>
		img.decode().catch(() => new Promise<void>((resolve) => {
			if (img.complete) return resolve();
			img.addEventListener('load', () => resolve(), { once: true });
			img.addEventListener('error', () => resolve(), { once: true });
		}))
	));

	return () => {
		for (const [img, src] of imgOriginals) img.src = src;
		for (const [el, props] of cssUrlOriginals) {
			for (const [cssProp, orig] of props) {
				el.style.setProperty(cssProp, orig);
			}
		}
	};
}

// ─── Video Export ─────────────────────────────────────────────

export type VideoFormat = 'mp4' | 'mov' | 'webm';

let _ffmpeg: FFmpeg | null = null;
let _ffmpegLoading = false;

// The ffmpeg core runs as WebAssembly in the page, so it is fetched with
// Subresource Integrity: a changed or tampered file from the CDN fails to load
// instead of running. Hashes are for @ffmpeg/core(-mt)@0.12.6; update them with the version.
const FFMPEG_SRI = {
	mtJs: 'sha384-W///EnBaTc/koJ2li+z9tlVIZpfvrFSyePilMXKRK5PVInCGTUgCCX/CLz0XOJMK',
	mtWasm: 'sha384-FycsKH8SDTkBt19cTwetE082xjCaWrSu1JpBG7O1+kZRu1xnfgD4rAiCnpRPQQSX',
	mtWorker: 'sha384-32plzPULGD7+hN54cJPtCAjBlATPw/00oahYoyI5MlZ6CP5/IZJ/rkeUJ6PW/Ozy',
	js: 'sha384-H+a0XSA2fcJYIUwy5Jos26+RdN3Flo5q2jQgu1A8XtvG3RxpnEb71F1GOk89G2Qm',
	wasm: 'sha384-SnAthyn82idS4YdVo46XOl86g1sUylqtN6BEYmPDFqzVO3Z3O/Xj1tVlyFqgyW4K'
};

async function verifiedBlobURL(url: string, mime: string, integrity: string): Promise<string> {
	const res = await fetch(url, { integrity, credentials: 'omit' });
	if (!res.ok) throw new Error(`Could not load ${url}: ${res.status}`);
	return URL.createObjectURL(new Blob([await res.arrayBuffer()], { type: mime }));
}

/** Get or initialize the shared FFmpeg instance */
async function getFFmpeg(onLog?: (msg: string) => void): Promise<FFmpeg> {
	if (_ffmpeg && _ffmpeg.loaded) return _ffmpeg;
	if (_ffmpegLoading) {
		while (_ffmpegLoading) await new Promise((r) => setTimeout(r, 100));
		if (_ffmpeg?.loaded) return _ffmpeg;
	}
	_ffmpegLoading = true;
	const ffmpeg = new FFmpeg();
	if (onLog) ffmpeg.on('log', ({ message }) => onLog(message));
	try {
		const useMT = typeof SharedArrayBuffer !== 'undefined';
		if (useMT) {
			const base = 'https://unpkg.com/@ffmpeg/core-mt@0.12.6/dist/esm/';
			await ffmpeg.load({
				coreURL: await verifiedBlobURL(base + 'ffmpeg-core.js', 'text/javascript', FFMPEG_SRI.mtJs),
				wasmURL: await verifiedBlobURL(base + 'ffmpeg-core.wasm', 'application/wasm', FFMPEG_SRI.mtWasm),
				workerURL: await verifiedBlobURL(base + 'ffmpeg-core.worker.js', 'text/javascript', FFMPEG_SRI.mtWorker)
			});
		} else {
			const base = 'https://unpkg.com/@ffmpeg/core@0.12.6/dist/esm/';
			await ffmpeg.load({
				coreURL: await verifiedBlobURL(base + 'ffmpeg-core.js', 'text/javascript', FFMPEG_SRI.js),
				wasmURL: await verifiedBlobURL(base + 'ffmpeg-core.wasm', 'application/wasm', FFMPEG_SRI.wasm)
			});
		}
	} catch (err) {
		_ffmpegLoading = false;
		throw err;
	}
	_ffmpeg = ffmpeg;
	_ffmpegLoading = false;
	return ffmpeg;
}

/**
 * Capture frames and stream them directly to FFmpeg's virtual filesystem,
 * then encode and return the video.
 *
 * Previous approach stored ALL frame Blobs in a JS array, which for a
 * 2s/30fps/1080p animation could consume 200-300MB+ of heap and crash
 * the tab. This version writes each frame to FFmpeg's WASM FS immediately
 * after capture and releases the Blob, keeping JS heap usage constant.
 */
export async function captureAndExportVideo(
	element: HTMLElement,
	duration: number,
	fps: number,
	onFrame: (time: number) => void,
	width: number,
	height: number,
	loop: boolean,
	format: VideoFormat = 'mp4',
	resolution: AnimResolution = '1080p',
	onProgress?: (pct: number) => void,
	onStatus?: (msg: string) => void,
	onLog?: (msg: string) => void,
	isCancelled?: () => boolean
): Promise<Blob | null> {
	const clampedFps = Math.min(fps, MAX_EXPORT_FPS);
	const totalFrames = Math.ceil((duration / 1000) * clampedFps);
	const frameInterval = duration / totalFrames;
	const pixelRatio = computeExportPixelRatio(element, resolution);

	// ── Phase 1: Load FFmpeg while pre-inlining images ──
	onStatus?.('Loading FFmpeg...');
	onProgress?.(0);

	const [ffmpeg, restoreImages] = await Promise.all([
		getFFmpeg(onLog),
		preInlineImages(element)
	]);

	// Strip the viewScale CSS transform so html-to-image captures at full size
	const restoreTransform = stripTransformForCapture(element);

	let frameCount = 0;

	try {
		// ── Phase 2: Capture frames → stream to FFmpeg FS ──
		onStatus?.('Capturing frames...');

		for (let i = 0; i < totalFrames; i++) {
			if (isCancelled?.()) return null;

			const time = i * frameInterval;
			onFrame(time);

			// Yield to let Svelte flush DOM updates
			await new Promise<void>((r) => setTimeout(r, 0));

			const blob = await toBlob(element, { pixelRatio, cacheBust: false, filter: exportFilter });
			if (blob) {
				// Write frame directly to FFmpeg FS — blob is GC'd after this
				const data = new Uint8Array(await blob.arrayBuffer());
				const frameName = `frame${String(frameCount).padStart(5, '0')}.png`;
				await ffmpeg.writeFile(frameName, data);
				frameCount++;
			}
			// Frame capture is 70% of total progress
			onProgress?.((i + 1) / totalFrames * 70);
		}
	} finally {
		// Restore original image sources and CSS transform
		restoreImages();
		restoreTransform();
	}

	if (isCancelled?.() || frameCount === 0) return null;

	// If looping, duplicate frames in FFmpeg FS (just copy references)
	if (loop) {
		onStatus?.('Preparing loop...');
		for (let i = 0; i < frameCount; i++) {
			const srcName = `frame${String(i).padStart(5, '0')}.png`;
			const dstName = `frame${String(frameCount + i).padStart(5, '0')}.png`;
			const data = await ffmpeg.readFile(srcName);
			await ffmpeg.writeFile(dstName, data);
		}
	}

	const totalWrittenFrames = loop ? frameCount * 2 : frameCount;

	// ── Phase 3: Encode video ──
	onStatus?.('Encoding video...');
	onProgress?.(75);

	const ext = format === 'mov' ? 'mov' : format === 'webm' ? 'webm' : 'mp4';
	const outputFile = `output.${ext}`;

	if (format === 'webm') {
		await ffmpeg.exec([
			'-framerate', String(clampedFps),
			'-i', 'frame%05d.png',
			'-c:v', 'libvpx-vp9',
			'-pix_fmt', 'yuva420p',
			'-b:v', '2M',
			'-an',
			outputFile
		]);
	} else {
		const ew = width % 2 === 0 ? width : width + 1;
		const eh = height % 2 === 0 ? height : height + 1;
		await ffmpeg.exec([
			'-framerate', String(clampedFps),
			'-i', 'frame%05d.png',
			'-vf', `scale=${ew}:${eh}`,
			'-c:v', 'libx264',
			'-pix_fmt', 'yuv420p',
			'-preset', 'fast',
			'-crf', '18',
			'-an',
			outputFile
		]);
	}

	onProgress?.(90);
	onStatus?.('Reading output...');

	const result = await ffmpeg.readFile(outputFile);

	// Clean up FFmpeg FS
	for (let i = 0; i < totalWrittenFrames; i++) {
		await ffmpeg.deleteFile(`frame${String(i).padStart(5, '0')}.png`).catch(() => {});
	}
	await ffmpeg.deleteFile(outputFile).catch(() => {});

	onProgress?.(95);

	const mimeType = format === 'webm' ? 'video/webm'
		: format === 'mov' ? 'video/quicktime'
		: 'video/mp4';
	// FileData is `Uint8Array<ArrayBufferLike> | string` — copy into a fresh
	// ArrayBuffer-backed view so the Blob never aliases (possibly shared) WASM
	// memory. Also what makes this a valid BlobPart under TS 5.9.
	const bytes = typeof result === 'string' ? new TextEncoder().encode(result) : new Uint8Array(result);
	return new Blob([bytes], { type: mimeType });
}
