// Regression: tilting a phone from flat must not make its side buttons pop in or out.
// The wall hardware and the flat copy of the buttons used to switch on a hard threshold; they now cross-fade.
import test from 'node:test';
import assert from 'node:assert/strict';
import { wallAmounts, wallCosine, wallAmount, WALL_FADE } from '../../src/lib/body-depth.ts';

// A phone-shaped frame (display px), a little inset on every side.
const g = { W: 300, H: 620, railL: 6, railR: 294, railT: 6, railB: 614, d: 30 };
const sides = ['left', 'right', 'top', 'bottom'];

function sweep(axis, from, to, step) {
	const rows = [];
	for (let t = from; t <= to + 1e-9; t += step) {
		rows.push({ t, a: axis === 'y' ? wallAmounts(g, 0, t) : wallAmounts(g, t, 0) });
	}
	return rows;
}

test('a flat phone shows no wall: the flat buttons stay, nothing is added', () => {
	const a = wallAmounts(g, 0, 0);
	for (const s of sides) assert.equal(a[s], 0, `${s} wall must be hidden when square-on`);
});

test('amounts stay between 0 and 1', () => {
	for (const axis of ['x', 'y']) for (const { a } of sweep(axis, -80, 80, 0.5)) for (const s of sides) {
		assert.ok(a[s] >= 0 && a[s] <= 1, `${s} amount ${a[s]} out of range`);
	}
});

test('no wall jumps between neighbouring tilt angles (no popping buttons)', () => {
	// Steps of a twentieth of a degree: a visible pop would show as a jump of several percent in one step.
	for (const axis of ['x', 'y']) {
		const rows = sweep(axis, -60, 60, 0.05);
		for (let i = 1; i < rows.length; i++) for (const s of sides) {
			const jump = Math.abs(rows[i].a[s] - rows[i - 1].a[s]);
			assert.ok(jump < 0.03, `${s} wall jumped ${jump.toFixed(3)} between ${rows[i - 1].t.toFixed(2)} and ${rows[i].t.toFixed(2)} deg (axis ${axis})`);
		}
	}
});

test('a wall that turns toward the lens fades in over a few degrees and ends fully shown', () => {
	// Tilting around Y brings the right wall toward the lens for negative angles, the left wall for positive.
	const rows = sweep('y', 0, 45, 0.1);
	const seen = rows.map((r) => Math.max(r.a.left, r.a.right));
	assert.equal(seen[0], 0);
	assert.ok(seen.at(-1) > 0.999, 'fully shown by 45 degrees');
	for (let i = 1; i < seen.length; i++) assert.ok(seen[i] >= seen[i - 1] - 1e-9, 'fades in monotonically');
	const first = seen.findIndex((v) => v > 0.001), full = seen.findIndex((v) => v > 0.999);
	assert.ok((full - first) * 0.1 >= 1, 'the cross-fade spans at least a degree, not a single frame');
});

test('the smoothstep is flat at both ends so the fade has no kink', () => {
	assert.equal(wallAmount(-1), 0);
	assert.equal(wallAmount(0), 0);
	assert.equal(wallAmount(WALL_FADE), 1);
	assert.equal(wallAmount(1), 1);
	assert.ok(Math.abs(wallAmount(WALL_FADE * 0.5) - 0.5) < 1e-9);
});

test('the wall facing the lens is the one the cosine says it is', () => {
	assert.ok(wallCosine('right', g, 0, -30) > wallCosine('left', g, 0, -30));
	assert.ok(wallCosine('left', g, 0, 30) > wallCosine('right', g, 0, 30));
});
