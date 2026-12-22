#!/usr/bin/env node
// Writes one self-contained page that shows the shipped 3D phones with the shipped look, in any browser:
//   node tools/phones3d/preview.mjs [out.html] [screenshot.jpg|png]
import { readFileSync, writeFileSync } from 'node:fs';
import { FINISHES } from './specs.mjs';
import { BIN, INDEX } from './build.mjs';

const out = process.argv[2] ?? 'phones3d-preview.html';
const here = (p) => new URL(p, import.meta.url);
const demo = process.argv[3] ?? here('../../apple/App/Resources/DemoScreen.jpg');
const index = JSON.parse(readFileSync(INDEX, 'utf8')), all = readFileSync(BIN);

// Only the phones with a body of their own, repacked so the page carries nothing it does not show.
const parts = [], models = [];
let at = 0;
for (const m of index.models.filter((m) => FINISHES[m.device])) {
	const v = all.subarray(m.vertexOffset, m.vertexOffset + m.vertexCount * 16), ix = all.subarray(m.indexOffset, m.indexOffset + m.indexCount * 2);
	const pad = Buffer.alloc((4 - ((v.length + ix.length) % 4)) % 4);
	models.push({ device: m.device, body: m.body, vertexOffset: at, indexOffset: at + v.length, indexCount: m.indexCount, screenAspect: m.screenAspect });
	parts.push(v, ix, pad); at += v.length + ix.length + pad.length;
}
const data = { unit: index.unit, finishes: index.finishes, models, bin: Buffer.concat(parts).toString('base64') };
const type = String(demo).endsWith('.png') ? 'png' : 'jpeg';
const page = readFileSync(here('preview.html'), 'utf8')
	.replace('/*LOOK*/', () => readFileSync(here('../../apple/Sources/MonkrKit/Resources/phone-studio.txt'), 'utf8'))
	.replace('/*DATA*/', () => JSON.stringify(data))
	.replace('/*DEMO*/', () => `data:image/${type};base64,${readFileSync(demo).toString('base64')}`);
writeFileSync(out, page);
console.log(`${out}: ${(page.length / 1e6).toFixed(2)} MB`);
