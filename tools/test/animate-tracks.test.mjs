// `monkr animate --tracks`: each device's own keyframes, and refusing a file that would silently do nothing.
import test from 'node:test';
import assert from 'node:assert/strict';
import { register } from 'node:module';
// animation.ts names its neighbours without an extension, as the bundler allows.
register('data:text/javascript,' + encodeURIComponent(`export async function resolve(s, c, n) {
	try { return await n(s, c); } catch (e) { if (s.startsWith('.')) return n(s + '.ts', c); throw e; } }`));
const { buildCustomTracks, getValueAtTime } = await import('../../src/lib/animation.ts');

const ids = ['a', 'b'];
const track = (more = {}) => ({ object: 1, property: 'tiltY', keyframes: [{ time: 0, value: -20 }, { time: 1000, value: 0, ease: 'out' }], ...more });

test('a track moves the device it names, by place or by id', () => {
	assert.equal(buildCustomTracks([track()], ids)[0].targetId, 'b');
	assert.equal(buildCustomTracks([track({ object: 'a' })], ids)[0].targetId, 'a');
});

test('values start and end where the file says, whatever the ease', () => {
	for (const ease of [undefined, 'in-out', 'out', 'back', 'linear', 'hold']) {
		const [t] = buildCustomTracks([track({ keyframes: [{ time: 0, value: -20 }, { time: 1000, value: 5, ease }] })], ids);
		assert.equal(getValueAtTime(t, 0), -20);
		assert.ok(Math.abs(getValueAtTime(t, 1000) - 5) < 1e-9);
		assert.ok(Math.abs(getValueAtTime(t, 5000) - 5) < 1e-9);
	}
});

test('back overshoots, out does not', () => {
	const peak = (ease) => {
		const [t] = buildCustomTracks([track({ keyframes: [{ time: 0, value: 0 }, { time: 1000, value: 1, ease }] })], ids);
		return Math.max(...Array.from({ length: 101 }, (_, i) => getValueAtTime(t, i * 10)));
	};
	assert.ok(peak('back') > 1.02);
	assert.ok(peak('out') <= 1);
});

test('a file that names something that is not there is refused', () => {
	assert.throws(() => buildCustomTracks([track({ object: 5 })], ids), /no device/);
	assert.throws(() => buildCustomTracks([track({ property: 'opacity' })], ids), /unknown property/);
	assert.throws(() => buildCustomTracks([track({ keyframes: [] })], ids), /no keyframes/);
	assert.throws(() => buildCustomTracks([track({ keyframes: [{ time: 0, value: 'x' }] })], ids), /a time and a value/);
	assert.throws(() => buildCustomTracks([track({ keyframes: [{ time: 0, value: 1, ease: 'bounce' }] })], ids), /unknown ease/);
});
