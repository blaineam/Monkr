// Pure geometry for the body-depth extrusion, kept free of Svelte so it can be tested on its own.

export type Vec3 = [number, number, number];
export type WallSide = 'left' | 'right' | 'top' | 'bottom';

export const PERSPECTIVE = 1200;

/**
 * How far (as a cosine) a wall has to turn toward the lens before it is shown at full strength.
 * Between "edge-on" (0) and this value the wall and the flat copy of its hardware cross-fade.
 * A hard switch at 0 made the volume and side buttons pop in or out the moment a flat phone began to tilt.
 */
export const WALL_FADE = 0.14;

/** Same order as the CSS transform: rotateY is applied to the point first, then rotateX. */
export function rotate([x, y, z]: Vec3, tiltX: number, tiltY: number): Vec3 {
	const a = (tiltX * Math.PI) / 180;
	const b = (tiltY * Math.PI) / 180;
	const x1 = x * Math.cos(b) + z * Math.sin(b);
	const z1 = -x * Math.sin(b) + z * Math.cos(b);
	return [x1, y * Math.cos(a) - z1 * Math.sin(a), y * Math.sin(a) + z1 * Math.cos(a)];
}

const NORMALS: Record<WallSide, Vec3> = { left: [-1, 0, 0], right: [1, 0, 0], top: [0, -1, 0], bottom: [0, 1, 0] };

export interface BodyGeometry {
	/** Display size of the frame. */
	W: number;
	H: number;
	/** Outer edge of the band on each side, in display px. */
	railL: number;
	railR: number;
	railT: number;
	railB: number;
	/** Thickness of the body. */
	d: number;
}

/** Middle of each wall, relative to the centre of the frame. */
export function wallMiddles(g: BodyGeometry): Record<WallSide, Vec3> {
	return {
		left: [g.railL - g.W / 2, 0, -g.d / 2],
		right: [g.railR - g.W / 2, 0, -g.d / 2],
		top: [0, g.railT - g.H / 2, -g.d / 2],
		bottom: [0, g.railB - g.H / 2, -g.d / 2]
	};
}

/** Cosine of the angle between a wall's outward normal and the direction from the wall to the lens (> 0: facing it). */
export function wallCosine(side: WallSide, g: BodyGeometry, tiltX: number, tiltY: number): number {
	const n = rotate(NORMALS[side], tiltX, tiltY);
	const p = rotate(wallMiddles(g)[side], tiltX, tiltY);
	const to: Vec3 = [-p[0], -p[1], PERSPECTIVE - p[2]];
	const len = Math.hypot(to[0], to[1], to[2]);
	return (n[0] * to[0] + n[1] * to[1] + n[2] * to[2]) / len;
}

/** 0 when edge-on or turned away, 1 when clearly facing the lens, smooth in between. */
export function wallAmount(cosine: number): number {
	const t = Math.min(1, Math.max(0, cosine / WALL_FADE));
	return t * t * (3 - 2 * t);
}

export function wallAmounts(g: BodyGeometry, tiltX: number, tiltY: number): Record<WallSide, number> {
	return {
		left: wallAmount(wallCosine('left', g, tiltX, tiltY)),
		right: wallAmount(wallCosine('right', g, tiltX, tiltY)),
		top: wallAmount(wallCosine('top', g, tiltX, tiltY)),
		bottom: wallAmount(wallCosine('bottom', g, tiltX, tiltY))
	};
}
