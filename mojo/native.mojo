# Small native Mojo port: WKB reading plus area, centroid, convex hull and
# point in polygon for single-ring polygons. Same algorithms as native/native.ha.
from std.math import abs


@fieldwise_init
struct Point(Comparable, Copyable, ImplicitlyCopyable, Movable):
    var x: Float64
    var y: Float64

    # Lexicographic order, for the convex hull sort.
    def __lt__(self, other: Self) -> Bool:
        return self.x < other.x or (self.x == other.x and self.y < other.y)

    def __eq__(self, other: Self) -> Bool:
        return self.x == other.x and self.y == other.y


# A closed ring (first == last) as interleaved x, y.
comptime Polygon = List[Float64]


# The callers check the record length first, so each read is in bounds.
@always_inline
def getf64(b: Span[UInt8, _], i: Int) -> Float64:
    return b.unsafe_ptr().unsafe_offset(i).unsafe_bitcast[Float64]().unsafe_load[alignment=1]()


@always_inline
def getu32(b: Span[UInt8, _], i: Int) -> Int:
    return Int(b.unsafe_ptr().unsafe_offset(i).unsafe_bitcast[UInt32]().unsafe_load[alignment=1]())


# Little-endian WKB Point.
def parse_point(b: Span[UInt8, _]) raises -> Point:
    if len(b) != 21 or b[0] != 1 or getu32(b, 1) != 1:
        raise Error("invalid WKB point")
    return Point(getf64(b, 5), getf64(b, 13))


# Little-endian WKB Polygon with one ring.
def parse_polygon(b: Span[UInt8, _]) raises -> Polygon:
    if len(b) < 13 or b[0] != 1 or getu32(b, 1) != 3 or getu32(b, 5) != 1:
        raise Error("invalid WKB polygon")
    var n = getu32(b, 9)
    if len(b) != 13 + 16 * n:
        raise Error("invalid WKB polygon length")
    var p = Polygon(capacity=2 * n)
    for i in range(2 * n):
        p.append(getf64(b, 13 + 8 * i))
    return p^


# Unsigned shoelace area.
def area(p: Polygon) -> Float64:
    var s = 0.0
    var i = 0
    while i + 3 < len(p):
        s += p[i] * p[i + 3] - p[i + 2] * p[i + 1]
        i += 2
    return abs(s) / 2.0


# Area-weighted centroid; coordinates are shifted to the first vertex for accuracy.
def centroid(p: Polygon) -> Point:
    var x0 = p[0]
    var y0 = p[1]
    var a2 = 0.0
    var cx = 0.0
    var cy = 0.0
    var i = 0
    while i + 3 < len(p):
        var xa = p[i] - x0
        var ya = p[i + 1] - y0
        var xb = p[i + 2] - x0
        var yb = p[i + 3] - y0
        var cr = xa * yb - xb * ya
        a2 += cr
        cx += (xa + xb) * cr
        cy += (ya + yb) * cr
        i += 2
    return Point(x0 + cx / (3.0 * a2), y0 + cy / (3.0 * a2))


@always_inline
def cross(o: Point, a: Point, b: Point) -> Float64:
    return (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x)


# Area of the convex hull (Andrew's monotone chain).
def hull_area(p: Polygon) -> Float64:
    var n = len(p) // 2 - 1  # skip the closing vertex
    var pts = List[Point](capacity=n)
    for i in range(n):
        pts.append(Point(p[2 * i], p[2 * i + 1]))
    sort(pts)

    var h = List[Point](length=2 * n, fill=Point(0.0, 0.0))
    var k = 0
    for i in range(n):
        while k >= 2 and cross(h[k - 2], h[k - 1], pts[i]) <= 0.0:
            k -= 1
        h[k] = pts[i]
        k += 1
    var lower = k + 1
    var i = n - 1
    while i > 0:
        var q = pts[i - 1]
        while k >= lower and cross(h[k - 2], h[k - 1], q) <= 0.0:
            k -= 1
        h[k] = q
        k += 1
        i -= 1
    # h[0..k] is closed: h[k - 1] == h[0].
    var s = 0.0
    for j in range(k - 1):
        s += h[j].x * h[j + 1].y - h[j + 1].x * h[j].y
    return abs(s) / 2.0


# Crossing-number test; points exactly on the boundary may go either way.
def contains(p: Polygon, x: Float64, y: Float64) -> Bool:
    var inside = False
    var i = 0
    while i + 3 < len(p):
        var xa = p[i]
        var ya = p[i + 1]
        var xb = p[i + 2]
        var yb = p[i + 3]
        if (ya > y) != (yb > y) and x < xa + (y - ya) * (xb - xa) / (yb - ya):
            inside = not inside
        i += 2
    return inside


# --- SIMD versions. W edges per step; the scalar code finishes the tail. ---
# Widths measured best on Apple silicon (NEON, 2 x f64 per register):
# 8 for area, 4 for point in polygon. See README section 8.7.

comptime W_AREA = 8
comptime W_PIP = 4


# Each step loads vertices e .. e + W (2 * W values, twice, one vertex apart)
# and splits them into x and y lanes. The loop condition e + W <= edges keeps
# every load inside the ring.


# Unsigned shoelace area, W_AREA edges per step.
def area_simd(p: Polygon) -> Float64:
    comptime W = W_AREA
    var edges = len(p) // 2 - 1
    var acc = SIMD[DType.float64, W](0.0)
    var e = 0
    while e + W <= edges:
        var a = p.unsafe_ptr().unsafe_offset(2 * e).unsafe_load[width=2 * W]().deinterleave()
        var b = p.unsafe_ptr().unsafe_offset(2 * e + 2).unsafe_load[width=2 * W]().deinterleave()
        acc += a[0] * b[1] - b[0] * a[1]
        e += W
    var s = acc.reduce_add()
    while e < edges:
        s += p[2 * e] * p[2 * e + 3] - p[2 * e + 2] * p[2 * e + 1]
        e += 1
    return abs(s) / 2.0


# Crossing-number test, W_PIP edges per step. The point is inside when the
# total number of crossings is odd.
def contains_simd(p: Polygon, x: Float64, y: Float64) -> Bool:
    comptime W = W_PIP
    var edges = len(p) // 2 - 1
    var vx = SIMD[DType.float64, W](x)
    var vy = SIMD[DType.float64, W](y)
    var n = 0
    var e = 0
    while e + W <= edges:
        var a = p.unsafe_ptr().unsafe_offset(2 * e).unsafe_load[width=2 * W]().deinterleave()
        var b = p.unsafe_ptr().unsafe_offset(2 * e + 2).unsafe_load[width=2 * W]().deinterleave()
        var straddle = a[1].gt(vy).ne(b[1].gt(vy))
        var left = vx.lt(a[0] + (vy - a[1]) * (b[0] - a[0]) / (b[1] - a[1]))
        n += Int((straddle & left).cast[DType.int64]().reduce_add())
        e += W
    while e < edges:
        var xa = p[2 * e]
        var ya = p[2 * e + 1]
        var xb = p[2 * e + 2]
        var yb = p[2 * e + 3]
        if (ya > y) != (yb > y) and x < xa + (y - ya) * (xb - xa) / (yb - ya):
            n += 1
        e += 1
    return n % 2 == 1
