#!/usr/bin/env node
// Downloads the text-overlay fonts (src/lib/fonts.ts) into static/fonts/, so the site serves them itself:
// one folder per family with its .woff2 files, a font.css that names them, and the family's licence.
// Run it when the list of families changes, look at what it wrote, and commit static/fonts.
//
//   node scripts/fetch-fonts.mjs [Family ...]      no names = every family in the list
import { mkdir, readFile, rm, writeFile } from 'node:fs/promises';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
const WEIGHTS = [300, 400, 500, 600, 700, 800, 900];
// Google answers with .woff2 only for a browser it knows.
const UA = 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Safari/537.36';
const LICENCES = [['ofl', 'OFL.txt'], ['apache', 'LICENSE.txt'], ['ufl', 'UFL.txt'], ['ufl', 'LICENCE.txt']];

/** The families in src/lib/fonts.ts, and the folder name it gives each. */
export async function families() {
	const src = await readFile(join(ROOT, 'src/lib/fonts.ts'), 'utf8');
	return [...src.slice(src.indexOf('['), src.indexOf('];')).matchAll(/'([^']+)'/g)].map((m) => m[1]);
}
export const slug = (family) => family.toLowerCase().replace(/[^a-z0-9]+/g, '-');

/** Writes one family under `out`. Returns the number of files, or 0 when Google Fonts doesn't have the family. */
export async function fetchFamily(family, out, get = fetch) {
	const dir = join(out, slug(family));
	const files = new Map(); // remote address -> local name
	let css = '';
	for (const weight of WEIGHTS) {
		// One request per weight: a family without a weight refuses the whole request that names it.
		const res = await get(`https://fonts.googleapis.com/css2?family=${encodeURIComponent(family)}:wght@${weight}&display=swap`, { headers: { 'User-Agent': UA } });
		if (res.status === 400) continue;
		if (!res.ok) throw new Error(`${family} ${weight}: ${res.status}`);
		css += (await res.text()).replace(/url\((https:\/\/fonts\.gstatic\.com\/[^)]+\.woff2)\)/g, (_, url) => {
			if (!files.has(url)) files.set(url, `${slug(family)}-${files.size + 1}.woff2`);
			return `url(${files.get(url)})`;
		});
	}
	if (!files.size) return 0;
	if (/url\(["']?https?:/.test(css)) throw new Error(`${family}: a file was not in the expected form`);
	let licence;
	for (const [kind, name] of LICENCES) {
		const res = await get(`https://raw.githubusercontent.com/google/fonts/main/${kind}/${family.toLowerCase().replace(/[^a-z0-9]/g, '')}/${name}`);
		if (res.ok) { licence = await res.text(); break; }
	}
	if (!licence) throw new Error(`${family}: no licence found, so its files are not kept`);
	await rm(dir, { recursive: true, force: true });
	await mkdir(dir, { recursive: true });
	for (const [url, name] of files) {
		const res = await get(url);
		if (!res.ok) throw new Error(`${url}: ${res.status}`);
		await writeFile(join(dir, name), Buffer.from(await res.arrayBuffer()));
	}
	await writeFile(join(dir, 'LICENSE.txt'), licence);
	await writeFile(join(dir, 'font.css'), css);
	return files.size;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
	const wanted = process.argv.slice(2);
	for (const family of wanted.length ? wanted : await families()) {
		const n = await fetchFamily(family, join(ROOT, 'static/fonts'));
		console.log(n ? `${family}: ${n} files` : `${family}: not on Google Fonts, skipped`);
	}
}
