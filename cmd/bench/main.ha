// bench <geos|native> <data_dir> <reps>
// Prints CSV rows: impl,op,n,median_ms,min_ms,checksum
use endian;
use fmt;
use fs;
use geos;
use io;
use native;
use os;
use sort;
use strconv;
use time;

def WARMUP: size = 2;
def BUF: f64 = 0.1;

// Hare has no closures, so benchmark state lives in module globals.
let polys_wkb: [][]u8 = [];
let pts_wkb: [][]u8 = [];
let per: size = 0;
let ctx: *geos::context = null: *geos::context;
let gpolys: []*geos::geom = [];
let gpts: []*geos::geom = [];
let npolys: []native::polygon = [];
let npts: []native::point = [];

// Splits a file of [u32 LE length][WKB] records. Slices point into `buf`.
fn records(path: str) [][]u8 = {
	const f = os::open(path)!;
	defer io::close(f)!;
	const buf = io::drain(f)!;
	let out: [][]u8 = [];
	let i = 0z;
	for (i < len(buf)) {
		const n = endian::legetu32(buf[i..i + 4]): size;
		append(out, buf[i + 4..i + 4 + n])!;
		i += 4 + n;
	};
	return out;
};

fn cmp_f64(a: const *opaque, b: const *opaque) int = {
	const a = *(a: const *f64), b = *(b: const *f64);
	return if (a < b) -1 else if (a > b) 1 else 0;
};

fn bench(imp: str, op: str, reps: size, f: *fn() f64) void = {
	for (let i = 0z; i < WARMUP; i += 1) f();
	let t: []f64 = alloc([0.0...], reps)!;
	defer free(t);
	let sum = 0.0;
	for (let i = 0z; i < reps; i += 1) {
		const s = time::now(time::clock::MONOTONIC);
		sum = f();
		t[i] = time::diff(s, time::now(time::clock::MONOTONIC)): f64 / 1000000.0;
	};
	sort::sort(t, size(f64), &cmp_f64)!;
	fmt::printfln("{},{},{},{:.3f},{:.3f},{:.12e}",
		imp, op, len(polys_wkb), t[reps / 2], t[0], sum)!;
};

// --- hare-geos ---

fn gload(v: [][]u8) []*geos::geom = {
	let out: []*geos::geom = alloc([], len(v))!;
	for (let w .. v) append(out, geos::from_wkb(ctx, w)!)!;
	return out;
};

fn gfree(v: []*geos::geom) void = {
	for (let g .. v) geos::destroy(ctx, g);
	free(v);
};

fn g_load() f64 = {
	const v = gload(polys_wkb);
	const n = len(v);
	gfree(v);
	return n: f64;
};

fn g_area() f64 = {
	let s = 0.0;
	for (let g .. gpolys) s += geos::area(ctx, g)!;
	return s;
};

fn g_centroid() f64 = {
	let s = 0.0;
	for (let g .. gpolys) {
		const (x, y) = geos::centroid(ctx, g)!;
		s += x + y;
	};
	return s;
};

fn g_hull() f64 = {
	let s = 0.0;
	for (let g .. gpolys) {
		const h = geos::convex_hull(ctx, g)!;
		s += geos::area(ctx, h)!;
		geos::destroy(ctx, h);
	};
	return s;
};

fn g_pip() f64 = {
	let k = 0z;
	for (let i = 0z; i < len(gpolys); i += 1) {
		const pg = geos::prepare(ctx, gpolys[i])!;
		for (let q .. gpts[i * per..(i + 1) * per]) {
			if (geos::prepared_contains(ctx, pg, q)!) k += 1;
		};
		geos::prepared_destroy(ctx, pg);
	};
	return k: f64;
};

fn g_intersection() f64 = {
	let s = 0.0;
	for (let i = 0z; i + 1 < len(gpolys); i += 1) {
		const r = geos::intersection(ctx, gpolys[i], gpolys[i + 1])!;
		s += geos::area(ctx, r)!;
		geos::destroy(ctx, r);
	};
	return s;
};

fn g_buffer() f64 = {
	let s = 0.0;
	for (let g .. gpolys) {
		const b = geos::buffer(ctx, g, BUF, 8)!;
		s += geos::area(ctx, b)!;
		geos::destroy(ctx, b);
	};
	return s;
};

fn run_geos(reps: size) void = {
	ctx = geos::init();
	defer geos::finish(ctx);
	bench("hare-geos", "load", reps, &g_load);
	gpolys = gload(polys_wkb);
	gpts = gload(pts_wkb);
	defer { gfree(gpolys); gfree(gpts); };
	bench("hare-geos", "area", reps, &g_area);
	bench("hare-geos", "centroid", reps, &g_centroid);
	bench("hare-geos", "hull", reps, &g_hull);
	bench("hare-geos", "pip", reps, &g_pip);
	bench("hare-geos", "intersection", reps, &g_intersection);
	bench("hare-geos", "buffer", reps, &g_buffer);
};

// --- hare-native ---

fn nload() []native::polygon = {
	let out: []native::polygon = alloc([], len(polys_wkb))!;
	for (let w .. polys_wkb) append(out, native::parse_polygon(w)!)!;
	return out;
};

fn nfree(v: []native::polygon) void = {
	for (let p .. v) free(p);
	free(v);
};

fn n_load() f64 = {
	const v = nload();
	const n = len(v);
	nfree(v);
	return n: f64;
};

fn n_area() f64 = {
	let s = 0.0;
	for (let p .. npolys) s += native::area(p);
	return s;
};

fn n_centroid() f64 = {
	let s = 0.0;
	for (let p .. npolys) {
		const c = native::centroid(p);
		s += c.x + c.y;
	};
	return s;
};

fn n_hull() f64 = {
	let s = 0.0;
	for (let p .. npolys) s += native::hull_area(p)!;
	return s;
};

fn n_pip() f64 = {
	let k = 0z;
	for (let i = 0z; i < len(npolys); i += 1) {
		for (let q .. npts[i * per..(i + 1) * per]) {
			if (native::contains(npolys[i], q.x, q.y)) k += 1;
		};
	};
	return k: f64;
};

fn run_native(reps: size) void = {
	bench("hare-native", "load", reps, &n_load);
	npolys = nload();
	defer nfree(npolys);
	npts = alloc([], len(pts_wkb))!;
	defer free(npts);
	for (let w .. pts_wkb) append(npts, native::parse_point(w)!)!;
	bench("hare-native", "area", reps, &n_area);
	bench("hare-native", "centroid", reps, &n_centroid);
	bench("hare-native", "hull", reps, &n_hull);
	bench("hare-native", "pip", reps, &n_pip);
};

export fn main() void = {
	if (len(os::args) != 4) {
		fmt::fatalf("usage: {} <geos|native> <data_dir> <reps>", os::args[0]);
	};
	const dir = os::args[2];
	const reps = strconv::stoz(os::args[3])!;
	polys_wkb = records(fmt::asprintf("{}/polys.bin", dir)!);
	pts_wkb = records(fmt::asprintf("{}/points.bin", dir)!);
	per = len(pts_wkb) / len(polys_wkb);
	switch (os::args[1]) {
	case "geos" =>
		run_geos(reps);
	case "native" =>
		run_native(reps);
	case =>
		fmt::fatal("impl must be geos or native");
	};
};
