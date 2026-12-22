#!/usr/bin/env node
// Writes the 3D phones the native app ships: apple/Sources/MonkrKit/Resources/phones3d.{bin,json}.
//   node tools/phones3d/build.mjs
// phones3d.json lists each model with its byte range and where it sits on the frame art; phones3d.bin holds, per model,
// 16-byte vertices (int16 position x3, uint8 material, uint8 shade, int8 normal x3, one spare byte, uint16 uv x2)
// followed by uint16 triangle indices. Everything is little-endian. A test fails if the files drift from the specs.
import { writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { PHONES, FINISHES } from './specs.mjs';
import { buildPhone } from './mesh.mjs';

const dir = new URL('../../apple/Sources/MonkrKit/Resources/', import.meta.url);
export const BIN = fileURLToPath(new URL('phones3d.bin', dir));
export const INDEX = fileURLToPath(new URL('phones3d.json', dir));
export const UNIT = 1 / 350;                                   // mm per position step: room for +-93 mm

const round = (v, d = 4) => Number(v.toFixed(d));

export function pack(mesh) {
	const n = mesh.pos.length;
	if (n > 65535) throw new Error(`too many vertices for 16-bit indices: ${n}`);
	const v = Buffer.alloc(n * 16), ix = Buffer.alloc(mesh.idx.length * 2);
	for (let i = 0; i < n; i++) {
		const o = i * 16;
		mesh.pos[i].forEach((c, k) => v.writeInt16LE(Math.round(c / UNIT), o + k * 2));
		v.writeUInt8(mesh.mat[i], o + 6); v.writeUInt8(Math.round(Math.min(1, Math.max(0, mesh.ao[i])) * 255), o + 7);
		mesh.nor[i].forEach((c, k) => v.writeInt8(Math.round(c * 127), o + 8 + k));
		mesh.uv[i].forEach((c, k) => v.writeUInt16LE(Math.round(Math.min(1, Math.max(0, c)) * 65535), o + 12 + k * 2));
	}
	mesh.idx.forEach((q, i) => ix.writeUInt16LE(q, i * 2));
	return { v, ix };
}

export function buildAll() {
	const parts = [], models = [];
	let at = 0;
	for (const [device, spec] of Object.entries(PHONES)) {
		for (const body of spec.back ? ['device', 'neutral'] : ['neutral']) {
			const { mesh } = buildPhone(spec, { neutral: body === 'neutral' });
			const { v, ix } = pack(mesh);
			const pad = Buffer.alloc((4 - ((v.length + ix.length) % 4)) % 4);
			parts.push(v, ix, pad);
			const [l, r, t, b] = spec.rails;
			models.push({
				device, body, size: spec.size, vertexOffset: at, vertexCount: mesh.pos.length, indexOffset: at + v.length, indexCount: mesh.idx.length,
				// Middle of the body on the frame art and art pixels per mm, both as fractions of the art's width.
				centerX: round((l + r) / 2 / spec.art[0], 6), centerY: round((t + b) / 2 / spec.art[0], 6), artAspect: round(spec.art[1] / spec.art[0], 6),
				perMM: round((r - l) / spec.size[0] / spec.art[0], 8), screenAspect: round(spec.screen[2] / spec.screen[3], 6)
			});
			at += v.length + ix.length + pad.length;
		}
	}
	return { bin: Buffer.concat(parts), json: JSON.stringify({ version: 1, unit: UNIT, models, finishes: FINISHES }, null, 1) + '\n' };
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
	const { bin, json } = buildAll();
	writeFileSync(BIN, bin); writeFileSync(INDEX, json);
	const m = JSON.parse(json).models;
	console.log(`${m.length} models, ${(bin.length / 1e6).toFixed(2)} MB; largest ${Math.max(...m.map((x) => x.vertexCount))} vertices`);
}
