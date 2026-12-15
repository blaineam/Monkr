// The native app reads apple/.../devices.json; it must match the web registry.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { buildRegistry, buildPresets, OUT, PRESETS_OUT } from '../export-devices.mjs';

test('native devices.json matches the web registry', () => {
	assert.equal(readFileSync(OUT, 'utf8'), buildRegistry(), 'run: node tools/export-devices.mjs');
});

test('registry has the devices the CLI pipeline depends on', () => {
	const ids = new Set(JSON.parse(buildRegistry()).devices.map((d) => d.id));
	for (const id of ['iphone-17-pro-max', 'ipad-pro-13', 'apple-watch-series-10-46mm', 'macbook-pro-16']) assert.ok(ids.has(id), id);
});

test('native presets.json matches the web presets', () => {
	assert.equal(readFileSync(PRESETS_OUT, 'utf8'), buildPresets(), 'run: node tools/export-devices.mjs');
	const p = JSON.parse(buildPresets());
	assert.ok(p.canvas.length > 20 && p.gradients.length > 20 && p.templates.length > 5);
});
