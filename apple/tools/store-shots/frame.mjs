#!/usr/bin/env node
// Frames Monkr's own App Store captures with Monkr itself (the web renderer via `monkr render`), in Monkr's brand:
// near-black violet field, magenta-to-violet glow, a short headline above a real device frame.
// Marketing images only ever show the free app: no prices, no paywall, nothing paid.
//
//   node frame.mjs <captures-dir> <out-dir> [iphone|ipad|mac|duo]
//
// <captures-dir> holds the raw captures StoreShotsTests writes (MONKR_SNAP_DIR): iphone-<scene>.png, ipad-<scene>.png,
// mac-<scene>.png, duo-inner-<scene>.png, duo-cover-<scene>.png. Output: <out-dir>/<target>/NN-<scene>.png
import { readFileSync, writeFileSync, mkdirSync, existsSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { join, dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { tmpdir } from 'node:os';

const MONKR_DIR = process.env.MONKR_DIR || join(process.env.HOME, 'Documents/scripts/monkr');
const [cap, out, only] = process.argv.slice(2);
if (!cap || !out) { console.error('usage: frame.mjs <captures-dir> <out-dir> [target]'); process.exit(2); }

const BRAND = {
	bg: 'radial-gradient(120% 70% at 50% 0%, rgba(217,70,239,0.38) 0%, rgba(124,58,237,0.20) 38%, rgba(11,10,20,0) 70%), linear-gradient(180deg, #160f2e 0%, #0b0a14 60%, #07060d 100%)',
	headline: '#ffffff'
};

// scene order = App Store order. Headlines describe only what the free app does.
const SCENES = [
	['hero', 'Beautiful device mockups in seconds'],
	['tilt', 'Tilt, rotate and add depth'],
	['light', 'Backgrounds that make it pop'],
	['export', 'Export a sharp image or short video']
];

// canvas = ASC size; scale/placement tuned per target.
const TARGETS = {
	iphone: { canvas: [1320, 2868], preset: 'iPhone 6.9"', device: 'iphone-18-pro-max', color: 'black', scale: 1.6, y: 65, font: 96, textY: 17, pad: 40, icon: 150, textW: 96, ext: 'png' },
	ipad: { canvas: [2064, 2752], preset: 'iPad 13"', device: 'ipad-pro-13', color: 'space-gray', scale: 2.6, y: 66, font: 112, textY: 19, pad: 40, icon: 180, textW: 96, ext: 'png' },
	mac: { canvas: [2880, 1800], preset: 'Mac 2880x1800', device: 'macbook-pro-16', color: 'silver', scale: 3.5, y: 64, font: 96, textY: 15, pad: 30, icon: 120, textW: 70, ext: 'png' }
};

function project(t, shot, headline) {
	const [w, h] = t.canvas;
	return {
		version: 3,
		background: { type: 'gradient', solidColor: '#0b0a14', gradientCss: BRAND.bg, gradientName: 'Monkr', imageUrl: '' },
		canvasSize: { width: w, height: h, presetName: t.preset },
		padding: t.pad,
		exportConfig: { scale: 1, format: t.ext },
		textOverlay: { enabled: false, text: '', fontSize: 48, color: '#ffffff', position: 'above', fontWeight: 600, fontFamily: 'Inter', textAlign: 'center', letterSpacing: 0, lineHeight: 1.2, x: 50, y: 10, tiltX: 0, tiltY: 0, rotation: 0, shadow: { enabled: false, color: 'rgba(0,0,0,0.5)', blur: 10, offsetX: 0, offsetY: 4 }, arcDegrees: 0, pathType: 'arc' },
		textBlocks: [{
			id: 'headline', text: headline, fontSize: t.font, color: BRAND.headline, position: 'custom', fontWeight: 700, fontFamily: 'Inter', textAlign: 'center',
			letterSpacing: -1.5, lineHeight: 1.12, x: 50, y: t.textY, tiltX: 0, tiltY: 0, rotation: 0,
			shadow: { enabled: false, color: 'rgba(0,0,0,0.5)', blur: 10, offsetX: 0, offsetY: 4 }, arcDegrees: 0, pathType: 'arc', maxWidth: t.textW
		}],
		sceneObjects: [{
			id: 'obj-1', deviceId: t.device, deviceColorId: t.color,
			screenshotUrl: 'data:image/png;base64,' + readFileSync(shot).toString('base64'), screenshotFile: null, extraScreenshots: [],
			x: 50, y: t.y, scale: t.scale, rotation: 0, tiltX: 0, tiltY: 0,
			shadow: { enabled: true, color: 'rgba(0,0,0,0.55)', blur: 80, spread: 0, offsetX: 0, offsetY: 24 },
			frameStyle: 'default', borderRadius: 16, glow: { enabled: false, color: 'rgba(255,255,255,0.6)', blur: 20, spread: 2 }
		}]
	};
}

// iPhone Duo: one ASC slot (APP_IPHONE_DUO) takes both panels. Each screen appears ONCE, opened (inner) or folded (cover).
// Monkr's inner bezel art is portrait, so the landscape capture is rotated 270 and the device 90 (what _shared/duo-screenshots.sh does).
const DUO = {
	plan: [['inner', 'hero'], ['inner', 'tilt'], ['inner', 'light'], ['cover', 'export']],
	inner: { canvas: [2853, 2007], preset: 'iPhone Duo inner', device: 'iphone-duo-inner-open', color: 'night-sky', scale: 3.2, rotation: 90 },
	cover: { canvas: [1398, 2034], preset: 'iPhone Duo cover', device: 'iphone-duo-outer-closed', color: 'night-sky', scale: 2.15, rotation: 0 }
};

// The Monkr M monogram (the app icon) as a small rounded badge centred above the headline.
const ICON = join(MONKR_DIR, 'apple/App/Resources/Assets.xcassets/AppIcon.appiconset/icon-1024.png');
function badge(file, t) {
	if (!t.icon) return;
	const r = Math.round(t.icon * 0.2237);
	const round = join(work, `icon-${t.icon}.png`);
	if (!existsSync(round)) {
		const mask = join(work, `mask-${t.icon}.png`);
		execFileSync('magick', ['-size', `${t.icon}x${t.icon}`, 'xc:black', '-fill', 'white', '-draw', `roundrectangle 0,0 ${t.icon - 1},${t.icon - 1} ${r},${r}`, mask]);
		execFileSync('magick', [ICON, '-resize', `${t.icon}x${t.icon}`, mask, '-alpha', 'off', '-compose', 'CopyOpacity', '-composite', round]);
	}
	execFileSync('magick', [file, round, '-gravity', 'north', '-geometry', `+0+${Math.round(t.icon * 0.45)}`, '-composite', file]);
}

const work = join(tmpdir(), `monkr-store-frame-${process.pid}`);
mkdirSync(work, { recursive: true });
if (!only || only === 'duo') {
	const dir = join(out, 'duo'); mkdirSync(dir, { recursive: true });
	DUO.plan.forEach(([posture, scene], i) => {
		const t = DUO[posture];
		let shot = join(cap, `duo-${posture}-${scene}.png`);
		if (!existsSync(shot)) { console.error(`skip duo/${posture}/${scene}: no capture`); return; }
		if (posture === 'inner') { const r = join(work, `rot-${scene}.png`); execFileSync('sips', ['-r', '270', shot, '--out', r], { stdio: 'ignore' }); shot = r; }
		const name = `${String(i + 1).padStart(2, '0')}-${posture}-${scene}`;
		const file = join(work, `duo-${name}.monkr`);
		const p = {
			version: 3, background: { type: 'gradient', solidColor: '#0b0a14', gradientCss: BRAND.bg, gradientName: 'Monkr', imageUrl: '' },
			canvasSize: { width: t.canvas[0], height: t.canvas[1], presetName: t.preset }, padding: 0, exportConfig: { scale: 1, format: 'png' },
			textOverlay: { enabled: false, text: '', fontSize: 48, color: '#ffffff', position: 'above', fontWeight: 600, fontFamily: 'Inter', textAlign: 'center', letterSpacing: 0, lineHeight: 1.2, x: 50, y: 10, tiltX: 0, tiltY: 0, rotation: 0, shadow: { enabled: false, color: 'rgba(0,0,0,0.5)', blur: 10, offsetX: 0, offsetY: 4 }, arcDegrees: 0, pathType: 'arc' },
			textBlocks: [],
			sceneObjects: [{ id: 'obj-1', deviceId: t.device, deviceColorId: t.color, screenshotUrl: 'data:image/png;base64,' + readFileSync(shot).toString('base64'), screenshotFile: null, extraScreenshots: [],
				x: 50, y: 50, scale: t.scale, rotation: t.rotation, tiltX: 0, tiltY: 0, shadow: { enabled: true, color: 'rgba(0,0,0,0.4)', blur: 60, spread: 0, offsetX: 0, offsetY: 0 },
				frameStyle: 'default', borderRadius: 16, glow: { enabled: false, color: 'rgba(255,255,255,0.6)', blur: 20, spread: 2 } }]
		};
		writeFileSync(file, JSON.stringify(p));
		const tmp = join(work, `out-duo-${name}`);
		execFileSync('node', [join(MONKR_DIR, 'bin/monkr.mjs'), 'render', file, '--out', tmp, '--format', 'png'], { stdio: ['ignore', 'ignore', 'inherit'] });
		execFileSync('sh', ['-c', `cp "${tmp}"/*.png "${join(dir, name + '.png')}"`]);
		console.log(`✓ duo/${name}`);
	});
}
for (const [key, t] of Object.entries(TARGETS)) {
	if (only && only !== key) continue;
	const dir = join(out, key); mkdirSync(dir, { recursive: true });
	SCENES.forEach(([scene, headline], i) => {
		const shot = join(cap, `${key}-${scene}.png`);
		if (!existsSync(shot)) { console.error(`skip ${key}/${scene}: no capture`); return; }
		const name = `${String(i + 1).padStart(2, '0')}-${scene}`;
		const file = join(work, `${key}-${name}.monkr`);
		writeFileSync(file, JSON.stringify(project(t, shot, headline)));
		const tmp = join(work, `out-${key}-${name}`);
		execFileSync('node', [join(MONKR_DIR, 'bin/monkr.mjs'), 'render', file, '--out', tmp, '--format', t.ext], { stdio: ['ignore', 'inherit', 'inherit'] });
		execFileSync('sh', ['-c', `cp "${tmp}"/*.${t.ext} "${join(dir, name + '.' + t.ext)}"`]);
		badge(join(dir, name + '.' + t.ext), t);
		console.log(`✓ ${key}/${name}`);
	});
}
