import test from 'node:test';
import assert from 'node:assert/strict';
import { captioned, parseCaptions } from '../../cli/render.mjs';

const project = () => ({
	canvasSize: { width: 1320, height: 2868 },
	textBlocks: [{ text: 'a', fontSize: 100 }, { text: 'b', fontSize: 100 }],
	sceneObjects: [{ screenshotUrl: 'one', screenshotFile: null, extraScreenshots: [{ url: 'two', file: null }] }]
});

test('captions: a line, several lines or none for each screenshot', () => {
	assert.deepEqual(parseCaptions('["x", ["y", "z"], null]'), [['x'], ['y', 'z'], null]);
	assert.throws(() => parseCaptions('{"x": 1}'), /JSON list/);
	assert.throws(() => parseCaptions('[1]'), /JSON list/);
});

test('captioned: one screenshot, its lines, the project itself untouched', () => {
	const p = project();
	const c = captioned(p, 'two', ['first', 'second'], 80);
	assert.equal(c.sceneObjects[0].screenshotUrl, 'two');
	assert.deepEqual(c.sceneObjects[0].extraScreenshots, []);
	assert.deepEqual(c.textBlocks.map((t) => [t.text, t.fontSize]), [['first', 80], ['second', 80]]);
	assert.deepEqual(p, project());
	assert.deepEqual(captioned(p, 'one', null, null).textBlocks, project().textBlocks);
	assert.deepEqual(captioned(p, 'one', ['only'], null).textBlocks.map((t) => t.text), ['only', 'b']);
});
