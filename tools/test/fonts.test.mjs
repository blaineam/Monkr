// The overlay fonts come from the site itself, and every family offered has its files.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { existsSync, mkdtempSync, readFileSync, readdirSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

import { families, fetchFamily, slug } from '../../scripts/fetch-fonts.mjs';

const ROOT = fileURLToPath(new URL('../../', import.meta.url));
// In the list, but not among Google's fonts: they have always shown in the system font.
const SYSTEM_FALLBACK = ['Satoshi', 'General Sans'];

test('no font is loaded from another company', () => {
	const src = readFileSync(join(ROOT, 'src/lib/fonts.ts'), 'utf8');
	assert.doesNotMatch(src, /https?:\/\//);
	assert.match(src, /media\(`\/fonts\//);
});

test('every family in the list has its files and licence in static/fonts', async () => {
	const list = await families();
	assert.ok(list.length > 50, `${list.length} families`);
	const missing = [];
	for (const family of list.filter((f) => !SYSTEM_FALLBACK.includes(f))) {
		const dir = join(ROOT, 'static/fonts', slug(family));
		if (!existsSync(join(dir, 'font.css')) || !existsSync(join(dir, 'LICENSE.txt'))) { missing.push(family); continue; }
		for (const [, file] of readFileSync(join(dir, 'font.css'), 'utf8').matchAll(/url\(([^)]+)\)/g)) {
			assert.match(file, /^[\w-]+\.woff2$/, family);
			assert.ok(existsSync(join(dir, file)), `${family}: ${file}`);
		}
	}
	assert.deepEqual(missing, [], 'run node scripts/fetch-fonts.mjs');
});

test('fetching a family keeps the weights it has, each file once, and its licence', async () => {
	const out = mkdtempSync(join(tmpdir(), 'monkr-fonts-'));
	const res = (status, body = '') => ({ ok: status === 200, status, text: async () => body, arrayBuffer: async () => new TextEncoder().encode(body).buffer });
	const get = async (url) => {
		if (url.includes('css2?family=Bebas%20Neue')) {
			const weight = url.match(/wght@(\d+)/)[1];
			if (!['400', '700'].includes(weight)) return res(400);
			return res(200, `@font-face { font-weight: ${weight}; src: url(https://fonts.gstatic.com/s/bebas/a.woff2) format('woff2'); }\n`);
		}
		if (url.endsWith('/ofl/bebasneue/OFL.txt')) return res(200, 'the licence');
		if (url.endsWith('.woff2')) return res(200, 'font bytes');
		return res(url.includes('css2') ? 400 : 404);
	};
	try {
		assert.equal(await fetchFamily('Bebas Neue', out, get), 1);
		const dir = join(out, 'bebas-neue');
		assert.deepEqual(readdirSync(dir).sort(), ['LICENSE.txt', 'bebas-neue-1.woff2', 'font.css']);
		assert.equal(readFileSync(join(dir, 'font.css'), 'utf8').match(/url\(bebas-neue-1\.woff2\)/g).length, 2);
		assert.equal(await fetchFamily('Satoshi', out, get), 0);
		assert.ok(!existsSync(join(out, 'satoshi')));
	} finally {
		rmSync(out, { recursive: true, force: true });
	}
});
