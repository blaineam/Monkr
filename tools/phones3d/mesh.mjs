// Builds one phone as triangles. Model space: millimetres, x right, y down, z toward the viewer, origin at the middle
// of the body, so the front glass sits at z = +thickness / 2. The renderer never culls, so winding does not matter.

export const MAT = { metal: 0, screen: 1, bezel: 2, back: 3, lens: 4, ring: 5, flash: 6, hole: 7, band: 8, island: 9 };

export class Mesh {
	pos = []; nor = []; uv = []; mat = []; ao = []; idx = [];
	vert(p, n, m, { uv = [0, 0], ao = 1 } = {}) {
		const l = Math.hypot(...n) || 1;
		this.pos.push(p); this.nor.push([n[0] / l, n[1] / l, n[2] / l]); this.uv.push(uv); this.mat.push(m); this.ao.push(ao);
		return this.pos.length - 1;
	}
	tri(a, b, c) { this.idx.push(a, b, c); }
	quad(a, b, c, d) { this.idx.push(a, b, c, a, c, d); }
}

const N = 2.4;                                        // superellipse power: curvature starts at zero, so sides flow into corners
const CUT = 1 - Math.pow(2, -1 / N);                  // how far such a corner of size 1 is cut back at 45 degrees

/** A rounded rectangle with soft corners. `cut` is the 45 degree cut-back in mm. Returns points and outward normals. */
export function outline(cx, cy, w, h, cut, seg = 20) {
	const R = Math.min(cut / CUT, w / 2, h / 2);
	const pts = [];
	const corner = (sx, sy, from) => {
		for (let i = 0; i <= seg; i++) {
			const t = (from ? 1 - i / seg : i / seg) * (Math.PI / 2);
			const c = Math.cos(t), s = Math.sin(t);
			const ex = Math.pow(c, 2 / N), ey = Math.pow(s, 2 / N);
			const n = [sx * Math.pow(ex, N - 1), sy * Math.pow(ey, N - 1)];
			const l = Math.hypot(...n);
			pts.push({ x: cx + sx * (w / 2 - R + R * ex), y: cy + sy * (h / 2 - R + R * ey), nx: n[0] / l, ny: n[1] / l });
		}
	};
	corner(1, 1, false); corner(-1, 1, true); corner(-1, -1, false); corner(1, -1, true);
	return pts;
}

export function circle(cx, cy, r, seg = 56) {
	return Array.from({ length: seg }, (_, i) => {
		const a = (i / seg) * 2 * Math.PI;
		return { x: cx + r * Math.cos(a), y: cy + r * Math.sin(a), nx: Math.cos(a), ny: Math.sin(a) };
	});
}

/** A capsule, long axis along y. */
export function pill(cx, cy, w, h, seg = 12) {
	const r = w / 2, pts = [];
	for (let i = 0; i <= seg; i++) { const a = (i / seg) * Math.PI; pts.push({ x: cx + r * Math.cos(a), y: cy + h / 2 - r + r * Math.sin(a), nx: Math.cos(a), ny: Math.sin(a) }); }
	for (let i = 0; i <= seg; i++) { const a = Math.PI + (i / seg) * Math.PI; pts.push({ x: cx + r * Math.cos(a), y: cy - h / 2 + r + r * Math.sin(a), nx: Math.cos(a), ny: Math.sin(a) }); }
	return pts;
}

/** Where a 2D shape is drawn: `at(x, y, height)` gives the 3D point, `dir(nx, ny, up)` turns a normal. */
export const plane = {
	front: (z) => ({ at: (x, y, h) => [x, y, z + h], dir: (a, b, u) => [a, b, u] }),
	back: (z) => ({ at: (x, y, h) => [x, y, z - h], dir: (a, b, u) => [a, b, -u] }),
	/** On a side wall: x runs across the thickness (z), y along the phone. */
	side: (x, s) => ({ at: (u, v, h) => [x + s * h, v, u], dir: (a, b, u) => [s * u, b, a] }),
	/** On the bottom wall: x along the phone's width, y across the thickness. */
	bottom: (y) => ({ at: (u, v, h) => [u, y + h, v], dir: (a, b, u) => [a, u, b] })
};

/**
 * Sweeps a profile round an outline: each step is { in: distance inward, h: height, mat, ao }. Normals come from the
 * profile's own slope; `crease` starts a new facet so an edge stays sharp.
 */
export function sweep(mesh, on, pts, steps) {
	const slope = (a, b) => { const di = b.in - a.in, dh = b.h - a.h, l = Math.hypot(di, dh) || 1; return [dh / l, di / l]; };   // [outward, up]
	const normal = (i, side) => {
		const prev = i > 0 && !(steps[i].crease && side > 0) ? slope(steps[i - 1], steps[i]) : null;
		const next = i < steps.length - 1 && !(steps[i].crease && side < 0) ? slope(steps[i], steps[i + 1]) : null;
		const a = prev ?? next, b = next ?? prev;
		return [a[0] + b[0], a[1] + b[1]];
	};
	const row = (i, side, mat) => pts.map((p) => {
		const s = steps[i], [o, u] = normal(i, side);
		return mesh.vert(on.at(p.x - p.nx * s.in, p.y - p.ny * s.in, s.h), on.dir(p.nx * o, p.ny * o, u), mat, { ao: s.ao ?? 1 });
	});
	for (let i = 0; i + 1 < steps.length; i++) {
		const mat = steps[i + 1].mat ?? steps[i].mat;
		const a = row(i, 1, mat), b = row(i + 1, -1, mat);
		for (let k = 0; k < pts.length; k++) { const j = (k + 1) % pts.length; mesh.quad(a[k], a[j], b[j], b[k]); }
	}
}

/** Fills an outline flat. `uv` maps a point to texture coordinates. */
export function fill(mesh, on, pts, h, mat, { inset = 0, uv = () => [0, 0], ao = 1 } = {}) {
	const q = pts.map((p) => [p.x - p.nx * inset, p.y - p.ny * inset]);
	const cx = q.reduce((s, p) => s + p[0], 0) / q.length, cy = q.reduce((s, p) => s + p[1], 0) / q.length;
	const n = on.dir(0, 0, 1);
	const c = mesh.vert(on.at(cx, cy, h), n, mat, { uv: uv(cx, cy), ao });
	const ring = q.map(([x, y]) => mesh.vert(on.at(x, y, h), n, mat, { uv: uv(x, y), ao }));
	for (let k = 0; k < ring.length; k++) mesh.tri(c, ring[k], ring[(k + 1) % ring.length]);
}

/** A quarter turn from vertical wall to flat top (or back), as profile steps. */
function turn(from, to, count, mat, ao = 1) {
	const out = [];
	for (let i = 0; i <= count; i++) {
		const t = (i / count) * (Math.PI / 2);
		const e = 2 / 2.3;
		out.push({ in: from.in + (to.in - from.in) * (1 - Math.pow(Math.cos(t), e)), h: from.h + (to.h - from.h) * Math.pow(Math.sin(t), e), mat, ao });
	}
	return out;
}

/** One camera: a polished collar standing on the surface, a dark recessed glass, and painted glass detail in the shader. */
function camera(mesh, surface, x, y, r, rise, under, reach) {
	const on = plane.back(surface), pts = circle(x, y, r);
	// A soft contact shadow on the surface around the collar.
	sweep(mesh, on, pts, [{ in: -reach, h: 0.01, mat: under, ao: 1 }, { in: -reach * 0.45, h: 0.012, mat: under, ao: 0.84 }, { in: -reach * 0.12, h: 0.014, mat: under, ao: 0.6 }, { in: 0, h: 0.016, mat: under, ao: 0.42 }]);
	sweep(mesh, on, pts, [
		{ in: 0, h: 0, mat: MAT.ring, ao: 0.55 }, { in: 0, h: rise - 0.45, mat: MAT.ring },
		...turn({ in: 0, h: rise - 0.45 }, { in: 0.5, h: rise }, 5, MAT.ring).slice(1),
		{ in: 0.95, h: rise, mat: MAT.ring }, { in: 1.2, h: rise - 0.3, mat: MAT.ring, ao: 0.5 }
	]);
	fill(mesh, on, pts, rise - 0.3, MAT.lens, { inset: 1.2, uv: (a, b) => [0.5 + (a - x) / (2 * (r - 1.2)), 0.5 + (b - y) / (2 * (r - 1.2))] });
}

function disc(mesh, on, x, y, r, mat, h = 0.02, ao = 1) {
	fill(mesh, on, circle(x, y, r, 36), h, mat, { ao, uv: (a, b) => [0.5 + (a - x) / (2 * r), 0.5 + (b - y) / (2 * r)] });
}

export function buildPhone(spec, { neutral = false } = {}) {
	const m = new Mesh();
	const [W, H, D] = spec.size, z = D / 2;
	const px = W / (spec.rails[1] - spec.rails[0]);                       // mm per art pixel
	const ax = (spec.rails[0] + spec.rails[1]) / 2, ay = (spec.rails[2] + spec.rails[3]) / 2;
	const X = (v) => (v - ax) * px, Y = (v) => (v - ay) * (H / (spec.rails[3] - spec.rails[2]));
	const body = outline(0, 0, W, H, spec.diag * px, 24);
	const soft = !neutral && spec.back === 'plateau';                     // the one-piece aluminium shell has a rounder back edge
	const rim = 1.15, frontTurn = Math.min(1.5, D * 0.2), backTurn = soft ? 2.5 : Math.min(1.5, D * 0.2);

	// Shell, from the back edge over the flat wall to the front edge and the lip that holds the glass.
	const front = plane.front(0);
	const cap = soft ? 2.6 : 1.5;                                         // how far in the flat back starts
	const wall = [
		...turn({ in: 0, h: -z + backTurn }, { in: cap, h: -z }, 9, MAT.metal).reverse(),
		...turn({ in: 0, h: z - frontTurn }, { in: rim, h: z - 0.12 }, 7, MAT.metal)
	];
	sweep(m, front, body, [...wall, { in: rim + 0.05, h: z - 0.55, mat: MAT.metal, ao: 0.35 }]);

	// Front glass: a black border with a fine edge (kept dim: it is thinner than a pixel and would sparkle), the screen, and the camera cut-out.
	sweep(m, front, body, [{ in: rim + 0.08, h: z - 0.55, mat: MAT.bezel, ao: 0.5 }, { in: rim + 0.12, h: z - 0.16, mat: MAT.bezel, ao: 0.2 }, { in: rim + 0.42, h: z, mat: MAT.bezel, ao: 0.2 }]);
	const [sx, sy, sw, sh] = spec.screen;
	const sl = X(sx), sr = X(sx + sw), st = Y(sy), sb = Y(sy + sh);
	const glass = outline((sl + sr) / 2, (st + sb) / 2, sr - sl, sb - st, 0.2929 * spec.radius * px, 24);
	const uv = (x, y) => [(x - sl) / (sr - sl), (y - st) / (sb - st)];
	fill(m, front, body, z, MAT.bezel, { inset: rim + 0.42 });
	fill(m, front, glass, z + 0.015, MAT.screen, { uv });
	if (!neutral && spec.island) {
		const [il, ir, it, ib] = spec.island;
		const l = X(sx + il), r = X(sx + ir), t = Y(sy + it), b = Y(sy + ib), hh = b - t;
		const across = pill(0, 0, hh, r - l, 16).map((p) => ({ x: (l + r) / 2 + p.y, y: (t + b) / 2 + p.x, nx: p.ny, ny: p.nx }));
		fill(m, front, across, z + 0.03, MAT.island);
		disc(m, front, r - hh / 2, (t + b) / 2, hh * 0.27, MAT.lens, z + 0.045);
	}

	const back = plane.back(-z);
	if (neutral || !spec.back) {
		// Neutral: a plain one-piece back. No cameras, buttons, ports or openings, so it stands for no particular phone.
		fill(m, back, body, 0, MAT.metal, { inset: cap });
		return { mesh: m, px };
	}

	// Openings along the bottom edge.
	const floor = plane.bottom(H / 2);
	const wide = (x, w, h) => pill(0, 0, h, w, 10).map((p) => ({ x: x + p.y, y: p.x, nx: p.ny, ny: p.nx }));
	fill(m, floor, wide(0, 9.3, 3.5), 0.012, MAT.ring, { ao: 0.75 });
	fill(m, floor, wide(0, 8.9, 3.1), 0.022, MAT.hole, { ao: 0.6 });
	fill(m, floor, wide(0, 6.6, 0.75), 0.032, MAT.ring, { ao: 0.35 });
	const hole = spec.back === 'bar' ? 0.62 : 0.78;
	for (const s of [-1, 1]) {
		disc(m, floor, s * 7.3, 0, 0.72, MAT.ring, 0.014, 0.6);
		disc(m, floor, s * 7.3, 0, 0.38, MAT.hole, 0.024);
		for (let i = 0; i < (spec.back === 'bar' ? 3 : 5); i++) disc(m, floor, s * (10.2 + i * 2.25), 0, hole, MAT.hole, 0.016);
	}

	// Buttons, and the flush camera control.
	const button = (side, a, b, w) => {
		const on = plane.side((side * W) / 2, side), y0 = Y(a), y1 = Y(b);
		fill(m, on, pill(0, (y0 + y1) / 2, w + 0.34, y1 - y0 + 0.34), 0.012, MAT.hole, { ao: 0.45 });
		const p = pill(0, (y0 + y1) / 2, w, y1 - y0);
		sweep(m, on, p, [{ in: 0, h: 0, mat: MAT.metal, ao: 0.6 }, ...turn({ in: 0, h: 0.2 }, { in: 0.38, h: 0.5 }, 5, MAT.metal)]);
		fill(m, on, p, 0.5, MAT.metal, { inset: 0.38 });
	};
	const bw = spec.back === 'bar' ? 2.3 : 2.9;
	for (const [a, b] of spec.left) button(-1, a, b, bw);
	for (const [a, b] of spec.right) button(1, a, b, bw);
	if (spec.control) {
		const on = plane.side(W / 2, 1), y0 = -H / 2 + spec.control[0], y1 = -H / 2 + spec.control[1];
		// Glass tinted like the band, in a polished ring, with a hairline gap: Apple's pictures show it matching every finish.
		const mid = (y0 + y1) / 2, run = y1 - y0;
		fill(m, on, pill(0, mid, bw + 0.44, run + 0.24), 0.012, MAT.hole, { ao: 0.6 });
		fill(m, on, pill(0, mid, bw + 0.2, run), 0.024, MAT.ring);
		fill(m, on, pill(0, mid, bw - 0.5, run - 0.7), 0.036, MAT.band, { ao: 0.9 });
	}

	// Antenna breaks: thin strips that follow the wall's own profile.
	const strip = (place, half) => {
		const pr = wall;
		const rows = pr.map((s, i) => {
			const a = pr[Math.max(0, i - 1)], b = pr[Math.min(pr.length - 1, i + 1)];
			const l = Math.hypot(b.in - a.in, b.h - a.h) || 1, o = (b.h - a.h) / l, u = (b.in - a.in) / l;
			return [-half, half].map((d) => { const { p, n } = place(d, -s.in + 0.012 * o, s.h + 0.012 * u, o, u); return m.vert(p, n, MAT.band); });
		});
		for (let i = 0; i + 1 < rows.length; i++) m.quad(rows[i][0], rows[i][1], rows[i + 1][1], rows[i + 1][0]);
	};
	const upright = (s, y) => strip((d, out, h, o, u) => ({ p: [s * (W / 2 + out), y + d, h], n: [s * o, 0, u] }), 0.42);
	const level = (s, x) => strip((d, out, h, o, u) => ({ p: [x + d, s * (H / 2 + out), h], n: [0, s * o, u] }), 0.42);
	for (const s of [-1, 1]) { upright(s, -H / 2 + H * 0.104); upright(s, -H / 2 + H * 0.893); }
	level(-1, -W / 2 + W * 0.785); level(1, -W / 2 + W * 0.215);

	// Back.
	const top = -H / 2;
	const inlaid = (pts, h, mat) => { fill(m, back, pts, h, MAT.hole, { inset: -0.08, ao: 1 }); fill(m, back, pts, h + 0.015, mat); };
	const raise = (pts, reach, run, rise, mat) => {
		// An S-shaped shoulder that starts slightly inside the shell, so there is never a gap under it.
		const steps = [{ in: -reach, h: -1.2, mat, ao: 0.9 }];
		for (let i = 0; i <= 14; i++) { const t = i / 14, s = t * t * (3 - 2 * t); steps.push({ in: -reach + (reach + run) * t, h: rise * s, mat, ao: 0.8 + 0.2 * s }); }
		sweep(m, back, pts, steps);
		fill(m, back, pts, rise, mat, { inset: run });
	};
	// Places come from the spec in mm from the left and top edges seen from behind; from the front, x runs the other way.
	const { deck, lens, flash, lidar, mic, width, glass: glassTop } = spec.cams;
	const at = ([x, y]) => [W / 2 - x, top + y];
	const lamp = (on, p, r, mat, h) => { disc(m, on, ...at(p), r, MAT.ring, h, 0.85); disc(m, on, ...at(p), r - 0.25, mat, h + 0.012); };
	const mid = top + (deck[0] + deck[1]) / 2, tall = deck[1] - deck[0];
	if (spec.back === 'plateau') {
		fill(m, back, body, 0, MAT.metal, { inset: cap });
		const rise = 2.7, run = 1.3, side = 4.4;                             // the deck's flat top is as wide as the glass below it
		raise(outline(0, mid, W - 2 * (side - run), tall + 2 * run, 3.3), 1.0, run, rise, MAT.metal);
		const top3 = plane.back(-z - rise);
		for (const p of lens) camera(m, -z - rise, ...at(p), 8.1, 1.75, MAT.metal, 1.1);
		lamp(top3, flash, 3.5, MAT.flash, 0.012); lamp(top3, lidar, 3.5, MAT.lens, 0.012);
		disc(m, top3, ...at(mic), 0.55, MAT.hole, 0.02);
		const pt = top + glassTop, pb = H / 2 - side;
		inlaid(outline(0, (pt + pb) / 2, W - 2 * side, pb - pt, 2.75), 0.012, MAT.back);
	} else {
		fill(m, back, body, 0.006, MAT.hole, { inset: cap - 0.06, ao: 0.6 }); fill(m, back, body, 0.02, MAT.back, { inset: cap + 0.06 });
		if (spec.back === 'pill') {
			const rise = 1.3, top3 = plane.back(-z - rise);
			raise(pill(at(lens[0])[0], mid, width, tall, 24), 0.7, 0.7, rise, MAT.back);
			for (const p of lens) camera(m, -z - rise, ...at(p), 8.05, 1.5, MAT.back, 0.28);
			lamp(back, flash, 3.0, MAT.flash, 0.024);
			disc(m, top3, ...at(mic), 0.55, MAT.hole, 0.02);
		} else if (spec.back === 'bar') {
			const rise = 3.6, top3 = plane.back(-z - rise);
			raise(outline(0, mid, width, tall, 3.5), 1.3, 1.7, rise, MAT.back);
			for (const p of lens) camera(m, -z - rise, ...at(p), 8.0, 1.9, MAT.back, 1.2);
			lamp(top3, flash, 3.0, MAT.flash, 0.012);
			disc(m, top3, ...at(mic), 0.9, MAT.hole, 0.02);
		}
	}
	return { mesh: m, px };
}
