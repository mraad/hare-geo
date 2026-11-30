// Thin, checked wrappers over ffi.ha. Every NULL / exception return becomes
// an error carrying the last GEOS message.
use strings;
use types::c;

// The message is owned by this module and valid until the next GEOS error.
export type error = !str;

export fn strerror(e: error) const str = e: str;

let lasterr: str = "";

fn on_error(msg: *const c::char, userdata: nullable *opaque) void = {
	free(lasterr);
	lasterr = match (strings::dup(c::tostr_unsafe(msg))) {
	case let s: str =>
		yield s;
	case nomem =>
		yield "";
	};
};

fn fail() error = lasterr: error;

// One context per thread; this benchmark is single-threaded.
export fn init() *context = {
	const ctx = match (init_r()) {
	case let p: *context =>
		yield p;
	case null =>
		abort("GEOS_init_r failed");
	};
	set_error_handler_r(ctx, &on_error, null);
	return ctx;
};

export fn finish(ctx: *context) void = finish_r(ctx);

fn check(g: nullable *geom) (*geom | error) = match (g) {
case let p: *geom =>
	yield p;
case null =>
	yield fail();
};

export fn from_wkb(ctx: *context, wkb: []u8) (*geom | error) =
	check(geom_from_wkb_buf_r(ctx, &wkb[0], len(wkb)));

export fn from_wkt(ctx: *context, wkt: str) (*geom | error) = {
	const s = c::fromstr(wkt)!;
	defer free(s);
	return check(geom_from_wkt_r(ctx, s));
};

export fn destroy(ctx: *context, g: *geom) void = geom_destroy_r(ctx, g);

export fn area(ctx: *context, g: *const geom) (f64 | error) = {
	let a = 0.0;
	if (area_r(ctx, g, &a) == 0) return fail();
	return a;
};

export fn centroid(ctx: *context, g: *const geom) ((f64, f64) | error) = {
	const c = check(get_centroid_r(ctx, g))?;
	defer destroy(ctx, c);
	let x = 0.0, y = 0.0;
	if (geom_get_x_r(ctx, c, &x) == 0 || geom_get_y_r(ctx, c, &y) == 0) {
		return fail();
	};
	return (x, y);
};

export fn convex_hull(ctx: *context, g: *const geom) (*geom | error) =
	check(convex_hull_r(ctx, g));

export fn intersection(ctx: *context, a: *const geom, b: *const geom) (*geom | error) =
	check(intersection_r(ctx, a, b));

export fn buffer(ctx: *context, g: *const geom, width: f64, quadsegs: int) (*geom | error) =
	check(buffer_r(ctx, g, width, quadsegs));

export fn prepare(ctx: *context, g: *const geom) (*prepared | error) = match (prepare_r(ctx, g)) {
case let p: *prepared =>
	yield p;
case null =>
	yield fail();
};

export fn prepared_destroy(ctx: *context, p: *prepared) void = prepared_destroy_r(ctx, p);

export fn prepared_contains(ctx: *context, p: *const prepared, g: *const geom) (bool | error) = {
	switch (prepared_contains_r(ctx, p, g): u8) {
	case 0 =>
		return false;
	case 1 =>
		return true;
	case =>
		return fail();
	};
};

@test fn wkt_area() void = {
	const ctx = init();
	defer finish(ctx);
	const g = from_wkt(ctx, "POLYGON((0 0, 2 0, 2 2, 0 2, 0 0))")!;
	defer destroy(ctx, g);
	assert(area(ctx, g)! == 4.0);
	const (x, y) = centroid(ctx, g)!;
	assert(x == 1.0 && y == 1.0);
};

@test fn bad_input_is_error() void = {
	const ctx = init();
	defer finish(ctx);
	assert(from_wkb(ctx, [1, 99, 0, 0, 0]) is error);
	assert(from_wkt(ctx, "POLYGON((0 0") is error);
	assert(len(lasterr) > 0);
};
