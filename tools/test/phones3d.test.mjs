// The 3D phones: the shipped files match their specs, the sizes are the published ones, and the neutral body stays neutral.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { PHONES, FINISHES } from '../phones3d/specs.mjs';
import { buildPhone, MAT } from '../phones3d/mesh.mjs';
import { buildAll, BIN, INDEX } from '../phones3d/build.mjs';
import { buildRegistry } from '../export-devices.mjs';

const registry = new Map(JSON.parse(buildRegistry()).devices.map((d) => [d.id, d]));

test('phones3d files match the specs', () => {
	const { bin, json } = buildAll();
	assert.equal(readFileSync(INDEX, 'utf8'), json, 'run: node tools/phones3d/build.mjs');
	assert.ok(readFileSync(BIN).equals(bin), 'run: node tools/phones3d/build.mjs');
});

test('every spec belongs to a phone in the registry, with a finish for each of its colours', () => {
	for (const [id, spec] of Object.entries(PHONES)) {
		const d = registry.get(id);
		assert.ok(d, id);
		assert.ok(Math.abs(spec.art[0] - d.pngW) <= 1 && Math.abs(spec.art[1] - d.pngH) <= 1, `${id} art size`);
		if (spec.back) assert.deepEqual(Object.keys(FINISHES[id]).sort(), d.colors.map((c) => c.slug).sort(), id);
	}
	for (const f of Object.values(FINISHES)) for (const c of Object.values(f)) for (const k of ['metal', 'back', 'ring', 'band']) assert.match(c[k], /^#[0-9a-f]{6}$/);
});

test('bodies have the published size and sound geometry', () => {
	for (const [id, spec] of Object.entries(PHONES)) {
		for (const neutral of spec.back ? [false, true] : [true]) {
			const { mesh } = buildPhone(spec, { neutral });
			const shell = mesh.pos.filter((_, i) => mesh.mat[i] === MAT.metal || mesh.mat[i] === MAT.bezel);
			const span = (k) => Math.max(...shell.map((p) => p[k])) - Math.min(...shell.map((p) => p[k]));
			const proud = neutral ? 0.01 : 1.01;                      // buttons stand up to half a millimetre out on each side
			assert.ok(span(0) >= spec.size[0] - 0.01 && span(0) <= spec.size[0] + proud, `${id} width ${span(0)}`);
			assert.ok(Math.abs(span(1) - spec.size[1]) < 0.05, `${id} height ${span(1)}`);
			assert.ok(span(2) >= spec.size[2] - 0.01 && span(2) <= spec.size[2] + 4, `${id} depth ${span(2)}`);
			assert.ok(mesh.pos.flat().every(Number.isFinite) && mesh.nor.every((n) => Math.abs(Math.hypot(...n) - 1) < 1e-6), `${id} numbers`);
			assert.ok(mesh.idx.every((i) => i < mesh.pos.length));
		}
	}
});

test('Camera Control sits below the side button, where Apple\'s user guide shows it on each model', () => {
	const middle = { 'iphone-18-pro': 98.3, 'iphone-18-pro-max': 112.8, 'iphone-17-pro': 98.3, 'iphone-17-pro-max': 112.8, 'iphone-17': 97.55, 'iphone-17-air': 105.15 };
	for (const [id, spec] of Object.entries(PHONES).filter(([, s]) => s.back)) {
		const { mesh } = buildPhone(spec);
		const [W, H] = spec.size;
		// Band-coloured glass between the two antenna breaks on the right-hand wall is Camera Control, on every finish.
		const ys = mesh.pos.filter((p, i) => mesh.mat[i] === MAT.band && Math.abs(p[0] - W / 2) < 0.1).map((p) => p[1] + H / 2).filter((y) => y > H * 0.15 && y < H * 0.85);
		const lo = Math.min(...ys), hi = Math.max(...ys);
		assert.ok(Math.abs((lo + hi) / 2 - middle[id]) < 0.05, `${id} ${(lo + hi) / 2}`);
		const side = ((spec.right[0][1] - spec.rails[2]) / (spec.rails[3] - spec.rails[2])) * H;
		assert.ok(lo > side + 15 && hi < H - 25, `${id} clear of the side button and the corner`);
	}
});

test('the shell faces outward', () => {
	const { mesh } = buildPhone(PHONES['iphone-18-pro'], { neutral: true });
	const wall = mesh.pos.map((p, i) => [p, mesh.nor[i], mesh.mat[i]]).filter(([p, , m]) => m === MAT.metal && Math.abs(p[2]) < 3);
	assert.ok(wall.length > 50 && wall.every(([p, n]) => p[0] * n[0] + p[1] * n[1] > 0));
});

test('a neutral body has nothing on it that points to a maker', () => {
	const marks = new Set([MAT.back, MAT.lens, MAT.ring, MAT.flash, MAT.hole, MAT.band, MAT.island]);
	for (const spec of Object.values(PHONES)) assert.ok(!buildPhone(spec, { neutral: true }).mesh.mat.some((m) => marks.has(m)));
});

test('the shared look stays in the common part of GLSL and Metal', () => {
	const s = readFileSync(new URL('../../apple/Sources/MonkrKit/Resources/phone-studio.txt', import.meta.url), 'utf8').replace(/\/\/.*$/gm, '');
	assert.doesNotMatch(s, /\b(inout|out|const|float[234]|mat[234]|texture)\b/);
});
