# Run: mojo run -I . test_native.mojo
from native import Polygon, area, centroid, hull_area, contains, parse_polygon, parse_point
from std.math import abs
from std.memory import bitcast


def square() -> Polygon:
    return [0.0, 0.0, 2.0, 0.0, 2.0, 2.0, 0.0, 2.0, 0.0, 0.0]


def triangle() -> Polygon:
    return [0.0, 0.0, 3.0, 0.0, 0.0, 3.0, 0.0, 0.0]


# L-shape: 2x2 square minus its top-right 1x1 quadrant.
def lshape() -> Polygon:
    return [0.0, 0.0, 2.0, 0.0, 2.0, 1.0, 1.0, 1.0, 1.0, 2.0, 0.0, 2.0, 0.0, 0.0]


def put_u32(mut b: List[UInt8], v: UInt32):
    for k in range(4):
        b.append(UInt8((v >> UInt32(8 * k)) & 0xFF))


def main() raises:
    if area(square()) != 4.0 or area(triangle()) != 4.5 or area(lshape()) != 3.0:
        raise Error("area")
    var c = centroid(square())
    if c.x != 1.0 or c.y != 1.0:
        raise Error("centroid square")
    c = centroid(triangle())
    if c.x != 1.0 or c.y != 1.0:
        raise Error("centroid triangle")
    c = centroid(lshape())
    if abs(c.x - 5.0 / 6.0) > 1e-12 or abs(c.y - 5.0 / 6.0) > 1e-12:
        raise Error("centroid lshape")
    if hull_area(square()) != 4.0 or hull_area(lshape()) != 3.5:
        raise Error("hull")
    var l = lshape()
    if not contains(l, 0.5, 0.5) or not contains(l, 0.5, 1.5) or contains(l, 1.5, 1.5):
        raise Error("contains lshape")
    if contains(square(), 3.0, 1.0):
        raise Error("contains square")

    var b = List[UInt8]()
    b.append(1)
    put_u32(b, 3)
    put_u32(b, 1)
    put_u32(b, 5)
    for v in square():
        var u = bitcast[DType.uint64](Float64(v))
        for k in range(8):
            b.append(UInt8((u >> UInt64(8 * k)) & 0xFF))
    if area(parse_polygon(b)) != 4.0:
        raise Error("wkb roundtrip")
    var bad = False
    try:
        _ = parse_polygon(b[:20])
    except:
        bad = True
    if not bad:
        raise Error("short polygon accepted")
    bad = False
    try:
        _ = parse_point(b)
    except:
        bad = True
    if not bad:
        raise Error("polygon accepted as point")
    print("all native tests pass")
