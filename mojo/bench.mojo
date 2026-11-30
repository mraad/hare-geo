# bench <data_dir> <reps>
# Prints CSV rows: impl,op,n,median_ms,min_ms,checksum
from native import Point, Polygon, parse_point, parse_polygon, area, area_simd, centroid, hull_area, contains, contains_simd
from std.benchmark import keep
from std.sys import argv, is_defined
from std.time import perf_counter_ns

comptime WARMUP = 2
# `-D ASSERT=none` removes the default bounds checks; label that build apart.
comptime IMP = "mojo-unchecked" if is_defined["ASSERT"]() else "mojo-native"


# Splits a file of [u32 LE length][WKB] records into byte lists.
def records(path: String) raises -> List[List[UInt8]]:
    var buf = open(path, "r").read_bytes()
    var out = List[List[UInt8]]()
    var i = 0
    while i < len(buf):
        var n = Int(buf[i]) | Int(buf[i + 1]) << 8 | Int(buf[i + 2]) << 16 | Int(buf[i + 3]) << 24
        if i + 4 + n > len(buf):
            raise Error("truncated record in " + path)
        out.append(List[UInt8](buf[i + 4 : i + 4 + n]))
        i += 4 + n
    return out^


def load(wkb: List[List[UInt8]]) raises -> List[Polygon]:
    var out = List[Polygon](capacity=len(wkb))
    for w in wkb:
        out.append(parse_polygon(w))
    return out^


struct Data(Movable):
    var wkb: List[List[UInt8]]
    var polys: List[Polygon]
    var pts: List[Point]
    var per: Int

    def __init__(out self, var wkb: List[List[UInt8]], var polys: List[Polygon], var pts: List[Point]):
        self.per = len(pts) // len(polys)
        self.wkb = wkb^
        self.polys = polys^
        self.pts = pts^

    # One pass of one operation; returns its checksum.
    def run(self, op: String) raises -> Float64:
        var s = 0.0
        if op == "load":
            var v = load(self.wkb)
            keep(v.unsafe_ptr())  # stop the optimizer from dropping the parse
            return Float64(len(v))
        elif op == "area":
            for p in self.polys:
                s += area(p)
        elif op == "centroid":
            for p in self.polys:
                var c = centroid(p)
                s += c.x + c.y
        elif op == "hull":
            for p in self.polys:
                s += hull_area(p)
        elif op == "area_simd":
            for p in self.polys:
                s += area_simd(p)
        elif op == "pip" or op == "pip_simd":
            var simd = op == "pip_simd"
            var k = 0
            for i in range(len(self.polys)):
                for j in range(i * self.per, (i + 1) * self.per):
                    var x = self.pts[j].x
                    var y = self.pts[j].y
                    if contains_simd(self.polys[i], x, y) if simd else contains(self.polys[i], x, y):
                        k += 1
            return Float64(k)
        else:
            raise Error("unknown op " + op)
        return s


def ms3(ns: Int) -> Float64:
    return Float64(Int(Float64(ns) / 1000.0 + 0.5)) / 1000.0


def bench(d: Data, imp: String, op: String, reps: Int) raises:
    for _ in range(WARMUP):
        _ = d.run(op)
    var t = List[Int](capacity=reps)
    var sum = 0.0
    for _ in range(reps):
        var s = perf_counter_ns()
        sum = d.run(op)
        t.append(Int(perf_counter_ns() - s))
    sort(t)
    print(imp, op.replace("_simd", ""), len(d.polys), ms3(t[reps // 2]), ms3(t[0]), sum, sep=",")


def main() raises:
    var a = argv()
    if len(a) != 3:
        raise Error("usage: bench <data_dir> <reps>")
    var dir = String(a[1])
    var reps = Int(String(a[2]))
    var wkb = records(dir + "/polys.bin")
    var pwkb = records(dir + "/points.bin")
    var polys = load(wkb)
    var pts = List[Point](capacity=len(pwkb))
    for w in pwkb:
        pts.append(parse_point(w))
    var d = Data(wkb^, polys^, pts^)
    for op in ["load", "area", "centroid", "hull", "pip"]:
        bench(d, IMP, op, reps)
    # SIMD code reads with unsafe loads, so a build without bounds checks
    # would time the same code again; run it in the default build only.
    comptime if not is_defined["ASSERT"]():
        for op in ["area_simd", "pip_simd"]:
            bench(d, "mojo-simd", op, reps)
