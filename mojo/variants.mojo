# Forms of the area loop, timed with the default bounds checks on.
# Run: mojo run -I mojo mojo/variants.mojo data/100000
from native import Polygon, area, parse_polygon
from std.math import abs
from std.sys import argv
from std.time import perf_counter_ns


# A: hoisted length, for-range.
def area_range(p: Polygon) -> Float64:
    var s = 0.0
    var n = len(p)
    for i in range(0, n - 3, 2):
        s += p[i] * p[i + 3] - p[i + 2] * p[i + 1]
    return abs(s) / 2.0


# B: element iteration, no indexing. Carries the previous vertex.
def area_iter(p: Polygon) -> Float64:
    var s = 0.0
    var px = 0.0
    var py = 0.0
    var x = 0.0
    var odd = False
    var first = True
    for v in p:
        if not odd:
            x = v
        else:
            if not first:
                s += px * v - x * py
            px = x
            py = v
            first = False
        odd = not odd
    return abs(s) / 2.0


# C: one span per pass; index the span.
def area_span(p: Polygon) -> Float64:
    var s = 0.0
    var sp = Span(p)
    for i in range(0, len(sp) - 3, 2):
        s += sp[i] * sp[i + 3] - sp[i + 2] * sp[i + 1]
    return abs(s) / 2.0


# D: unsigned indices, so no negative-index wrap.
def area_uint(p: Polygon) -> Float64:
    var s = 0.0
    var n = UInt(len(p))
    var i = UInt(0)
    while i + 3 < n:
        s += p[i] * p[i + 3] - p[i + 2] * p[i + 1]
        i += 2
    return abs(s) / 2.0


# E: unsafe_get; the loop condition keeps each read in bounds.
def area_unsafe(p: Polygon) -> Float64:
    var s = 0.0
    var i = 0
    while i + 3 < len(p):
        s += p.unsafe_get(i) * p.unsafe_get(i + 3) - p.unsafe_get(i + 2) * p.unsafe_get(i + 1)
        i += 2
    return abs(s) / 2.0


def time_it[f: def(p: Polygon) thin -> Float64](name: String, polys: List[Polygon]):
    var best = 1 << 62
    var sum = 0.0
    for _ in range(12):
        var t = perf_counter_ns()
        sum = 0.0
        for p in polys:
            sum += f(p)
        best = min(best, Int(perf_counter_ns() - t))
    print(name, Float64(best) / 1e6, "ms", sum)


def main() raises:
    var buf = open(String(argv()[1]) + "/polys.bin", "r").read_bytes()
    var polys = List[Polygon]()
    var i = 0
    while i < len(buf):
        var n = Int(buf[i]) | Int(buf[i + 1]) << 8 | Int(buf[i + 2]) << 16 | Int(buf[i + 3]) << 24
        polys.append(parse_polygon(Span(buf)[i + 4 : i + 4 + n]))
        i += 4 + n
    time_it[area]("while", polys)
    time_it[area_range]("range", polys)
    time_it[area_iter]("iter", polys)
    time_it[area_span]("span", polys)
    time_it[area_uint]("uint", polys)
    time_it[area_unsafe]("unsafe_get", polys)
