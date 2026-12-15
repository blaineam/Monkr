#!/usr/bin/env node
// Writes the merged device registry (hand-tuned entries + generated Apple bezels) as plain JSON for the
// native app: apple/Sources/MonkrKit/Resources/devices.json. The web registry stays the single source of
// truth (src/lib/stores/devices.svelte.ts); `npm test` fails if the committed JSON has drifted.
//   node tools/export-devices.mjs          write the file
//   node tools/export-devices.mjs --check  exit 1 when the file is out of date
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { mergeDevices } from '../src/lib/stores/devices.merge.js';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
export const OUT = join(root, 'apple/Sources/MonkrKit/Resources/devices.json');

export function buildRegistry() {
	const src = readFileSync(join(root, 'src/lib/stores/devices.svelte.ts'), 'utf8');
	const start = src.indexOf('const builtInDevices: DeviceMeta[] = [');
	const end = src.indexOf('\n];', start);
	if (start < 0 || end < 0) throw new Error('could not find builtInDevices in devices.svelte.ts');
	const literal = src.slice(start + 'const builtInDevices: DeviceMeta[] = '.length, end + 3);
	const hand = new Function(`return ${literal}`)();
	const generated = JSON.parse(readFileSync(join(root, 'src/lib/stores/devices.generated.json'), 'utf8')).devices;
	const devices = mergeDevices(hand, generated).map((d) => ({
		id: d.id, name: d.name, category: d.category, slug: d.slug,
		pngW: d.pngW, pngH: d.pngH, svgW: d.svgW, svgH: d.svgH, year: d.year,
		...(d.screenLeft !== undefined ? { screenLeft: d.screenLeft } : {}),
		...(d.screenTop !== undefined ? { screenTop: d.screenTop } : {}),
		colors: d.colors.map((c) => ({ id: c.id, name: c.name, slug: c.slug }))
	}));
	return JSON.stringify({ devices }, null, 1) + '\n';
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
	const next = buildRegistry();
	if (process.argv.includes('--check')) {
		let cur = '';
		try { cur = readFileSync(OUT, 'utf8'); } catch {}
		if (cur !== next) { console.error('apple devices.json is out of date: run node tools/export-devices.mjs'); process.exit(1); }
	} else { writeFileSync(OUT, next); console.log(`wrote ${OUT}`); }
}
