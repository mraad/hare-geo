// Raw declarations for the GEOS reentrant C API (geos_c.h, libgeos_c).
// Link with: hare build -lgeos_c
use types::c;

export type context = opaque;
export type geom = opaque;
export type prepared = opaque;

// GEOSMessageHandler_r: non-variadic, so a Hare function can implement it.
export type msghandler = fn(msg: *const c::char, userdata: nullable *opaque) void;

export @symbol("GEOS_init_r") fn init_r() nullable *context;
export @symbol("GEOS_finish_r") fn finish_r(ctx: *context) void;
export @symbol("GEOSContext_setErrorMessageHandler_r") fn set_error_handler_r(
	ctx: *context,
	h: *msghandler,
	userdata: nullable *opaque,
) nullable *msghandler;

export @symbol("GEOSGeomFromWKB_buf_r") fn geom_from_wkb_buf_r(
	ctx: *context,
	wkb: *const u8,
	sz: size,
) nullable *geom;
export @symbol("GEOSGeomFromWKT_r") fn geom_from_wkt_r(
	ctx: *context,
	wkt: *const c::char,
) nullable *geom;
export @symbol("GEOSGeom_destroy_r") fn geom_destroy_r(ctx: *context, g: *geom) void;

export @symbol("GEOSArea_r") fn area_r(ctx: *context, g: *const geom, out: *f64) int;
export @symbol("GEOSGetCentroid_r") fn get_centroid_r(ctx: *context, g: *const geom) nullable *geom;
export @symbol("GEOSGeomGetX_r") fn geom_get_x_r(ctx: *context, g: *const geom, out: *f64) int;
export @symbol("GEOSGeomGetY_r") fn geom_get_y_r(ctx: *context, g: *const geom, out: *f64) int;
export @symbol("GEOSConvexHull_r") fn convex_hull_r(ctx: *context, g: *const geom) nullable *geom;
export @symbol("GEOSIntersection_r") fn intersection_r(
	ctx: *context,
	a: *const geom,
	b: *const geom,
) nullable *geom;
export @symbol("GEOSBuffer_r") fn buffer_r(
	ctx: *context,
	g: *const geom,
	width: f64,
	quadsegs: int,
) nullable *geom;

export @symbol("GEOSPrepare_r") fn prepare_r(ctx: *context, g: *const geom) nullable *prepared;
export @symbol("GEOSPreparedGeom_destroy_r") fn prepared_destroy_r(ctx: *context, p: *prepared) void;
// Returns 1 = true, 0 = false, 2 = exception.
export @symbol("GEOSPreparedContains_r") fn prepared_contains_r(
	ctx: *context,
	p: *const prepared,
	g: *const geom,
) c::char;
