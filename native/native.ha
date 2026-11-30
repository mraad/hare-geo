// Small native Hare port: WKB reading plus area, centroid, convex hull and
// point-in-polygon for single-ring polygons.
use endian;
use math;
use sort;

// A closed ring (first == last) as interleaved x, y.
export type polygon = []f64;

export type point = struct { x: f64, y: f64 };

export type invalid = !void;

fn getf64(b: []u8, i: size) f64 = math::f64frombits(endian::legetu64(b[i..i + 8]));

// Little-endian WKB Point.
export fn parse_point(b: []u8) (point | invalid) = {
	if (len(b) != 21 || b[0] != 1 || endian::legetu32(b[1..5]) != 1) return invalid;
	return point { x = getf64(b, 5), y = getf64(b, 13) };
};

// Little-endian WKB Polygon with one ring. The caller frees the result.
export fn parse_polygon(b: []u8) (polygon | invalid | nomem) = {
	if (len(b) < 13 || b[0] != 1 || endian::legetu32(b[1..5]) != 3
			|| endian::legetu32(b[5..9]) != 1) {
		return invalid;
	};
	const n = endian::legetu32(b[9..13]): size;
	if (len(b) != 13 + 16 * n) return invalid;
	let p: polygon = alloc([0.0...], 2 * n)?;
	for (let i = 0z; i < 2 * n; i += 1) p[i] = getf64(b, 13 + 8 * i);
	return p;
};

// Unsigned shoelace area.
export fn area(p: polygon) f64 = {
	let s = 0.0;
	for (let i = 0z; i + 3 < len(p); i += 2) {
		s += p[i] * p[i + 3] - p[i + 2] * p[i + 1];
	};
	return math::absf64(s) / 2.0;
};

// Area-weighted centroid; coordinates are shifted to the first vertex for accuracy.
export fn centroid(p: polygon) point = {
	const x0 = p[0], y0 = p[1];
	let a2 = 0.0, cx = 0.0, cy = 0.0;
	for (let i = 0z; i + 3 < len(p); i += 2) {
		const xa = p[i] - x0, ya = p[i + 1] - y0;
		const xb = p[i + 2] - x0, yb = p[i + 3] - y0;
		const cr = xa * yb - xb * ya;
		a2 += cr;
		cx += (xa + xb) * cr;
		cy += (ya + yb) * cr;
	};
	return point { x = x0 + cx / (3.0 * a2), y = y0 + cy / (3.0 * a2) };
};

fn cmp_point(a: const *opaque, b: const *opaque) int = {
	const a = a: const *point, b = b: const *point;
	return if (a.x < b.x) -1 else if (a.x > b.x) 1
		else if (a.y < b.y) -1 else if (a.y > b.y) 1 else 0;
};

fn cross(o: point, a: point, b: point) f64 =
	(a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x);

// Area of the convex hull (Andrew's monotone chain).
export fn hull_area(p: polygon) (f64 | nomem) = {
	const n = len(p) / 2 - 1; // skip the closing vertex
	let pts: []point = alloc([point { ... }...], n)?;
	defer free(pts);
	for (let i = 0z; i < n; i += 1) pts[i] = point { x = p[2 * i], y = p[2 * i + 1] };
	sort::sort(pts, size(point), &cmp_point)?;

	let h: []point = alloc([point { ... }...], 2 * n)?;
	defer free(h);
	let k = 0z;
	for (let i = 0z; i < n; i += 1) {
		for (k >= 2 && cross(h[k - 2], h[k - 1], pts[i]) <= 0.0) k -= 1;
		h[k] = pts[i];
		k += 1;
	};
	const lower = k + 1;
	for (let i = n - 1; i > 0; i -= 1) {
		const q = pts[i - 1];
		for (k >= lower && cross(h[k - 2], h[k - 1], q) <= 0.0) k -= 1;
		h[k] = q;
		k += 1;
	};
	// h[0..k] is closed: h[k - 1] == h[0].
	let s = 0.0;
	for (let i = 0z; i + 1 < k; i += 1) s += h[i].x * h[i + 1].y - h[i + 1].x * h[i].y;
	return math::absf64(s) / 2.0;
};

// Crossing-number test; points exactly on the boundary may go either way.
export fn contains(p: polygon, x: f64, y: f64) bool = {
	let inside = false;
	for (let i = 0z; i + 3 < len(p); i += 2) {
		const xa = p[i], ya = p[i + 1], xb = p[i + 2], yb = p[i + 3];
		if ((ya > y) != (yb > y) && x < xa + (y - ya) * (xb - xa) / (yb - ya)) {
			inside = !inside;
		};
	};
	return inside;
};

const square: [_]f64 = [0.0, 0.0, 2.0, 0.0, 2.0, 2.0, 0.0, 2.0, 0.0, 0.0];
const triangle: [_]f64 = [0.0, 0.0, 3.0, 0.0, 0.0, 3.0, 0.0, 0.0];
// L-shape: 2x2 square minus its top-right 1x1 quadrant.
const lshape: [_]f64 = [0.0, 0.0, 2.0, 0.0, 2.0, 1.0, 1.0, 1.0, 1.0, 2.0, 0.0, 2.0, 0.0, 0.0];

@test fn area_known() void = {
	assert(area(square) == 4.0);
	assert(area(triangle) == 4.5);
	assert(area(lshape) == 3.0);
};

@test fn centroid_known() void = {
	const c = centroid(square);
	assert(c.x == 1.0 && c.y == 1.0);
	const c = centroid(triangle);
	assert(c.x == 1.0 && c.y == 1.0);
	const c = centroid(lshape); // (3 * 1 - 1 * 1.5) / 3 = 0.8333...
	assert(math::absf64(c.x - 5.0 / 6.0) < 1e-12 && math::absf64(c.y - 5.0 / 6.0) < 1e-12);
};

@test fn hull_known() void = {
	assert(hull_area(square)! == 4.0);
	assert(hull_area(lshape)! == 3.5); // the L's hull cuts the notch diagonally
};

@test fn contains_known() void = {
	assert(contains(lshape, 0.5, 0.5));
	assert(contains(lshape, 0.5, 1.5));
	assert(!contains(lshape, 1.5, 1.5)); // inside the notch
	assert(!contains(square, 3.0, 1.0));
};

@test fn wkb_roundtrip() void = {
	let b: [13 + 16 * 5]u8 = [0...];
	b[0] = 1;
	endian::leputu32(b[1..5], 3);
	endian::leputu32(b[5..9], 1);
	endian::leputu32(b[9..13], 5);
	for (let i = 0z; i < len(square); i += 1) {
		endian::leputu64(b[13 + 8 * i..21 + 8 * i], math::f64bits(square[i]));
	};
	const p = parse_polygon(b)!;
	defer free(p);
	assert(area(p) == 4.0);
	assert(parse_polygon(b[..20]) is invalid);
	assert(parse_point(b) is invalid);
};
