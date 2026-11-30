#!/usr/bin/env python3
"""Draw the README figures as SVG. Standard library only.

Usage: python3 docs/make_figures.py [data_dir]
  Reads results.csv. Writes the timings, ratios, mojo, inko and architecture SVGs.
  With data_dir (for example data/10000), also writes docs/img/sample-data.svg.
"""
import csv, math, statistics, struct, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
IMG = ROOT / "docs" / "img"

# Categorical slots 1-8 of the reference palette (validated, light surface).
IMPLS = [("rust-geo", "#257de0", "circle"), ("rust-geos", "#f47230", "square"),
         ("hare-geos", "#00b894", "diamond"), ("hare-native", "#f2a600", "triangle"),
         ("mojo-native", "#ee7fac", "tridown"), ("mojo-unchecked", "#008a17", "plus"),
         ("mojo-simd", "#6a4ce2", "x"), ("inko-native", "#ec4647", "ring")]
OPS = ["load", "area", "centroid", "hull", "pip", "intersection", "buffer"]
OP_LABEL = {"load": "load (WKB)", "area": "area", "centroid": "centroid", "hull": "convex hull",
            "pip": "point in polygon", "intersection": "intersection", "buffer": "buffer 0.1"}
TEXT, TEXT2, GRID, FONT = "#191919", "#666666", "#e5e5e5", "font-family:-apple-system,Segoe UI,Helvetica,Arial,sans-serif"


def medians():
    """(n, op, impl) -> median over rounds of the per-round median ms."""
    acc = {}
    with open(ROOT / "results.csv") as f:
        for r in csv.DictReader(f):
            acc.setdefault((int(r["n"]), r["op"], r["impl"]), []).append(float(r["median_ms"]))
    return {k: statistics.median(v) for k, v in acc.items()}


def marker(shape, x, y, color, r=5.5):
    ring = 'stroke="#ffffff" stroke-width="2"'
    if shape == "circle":
        return f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r}" fill="{color}" {ring}/>'
    if shape == "square":
        return f'<rect x="{x - r:.1f}" y="{y - r:.1f}" width="{2 * r}" height="{2 * r}" rx="1.5" fill="{color}" {ring}/>'
    if shape == "diamond":
        d = r * 1.3
        return f'<path d="M{x:.1f} {y - d:.1f}L{x + d:.1f} {y:.1f}L{x:.1f} {y + d:.1f}L{x - d:.1f} {y:.1f}Z" fill="{color}" {ring}/>'
    d = r * 1.25
    if shape == "ring":
        return f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r - 0.8}" fill="none" stroke="{color}" stroke-width="3"/>'
    if shape == "x":
        a = r * 0.95
        return (f'<path d="M{x - a:.1f} {y - a:.1f}L{x + a:.1f} {y + a:.1f}M{x + a:.1f} {y - a:.1f}L{x - a:.1f} {y + a:.1f}" '
                f'stroke="{color}" stroke-width="3.2" stroke-linecap="round"/>')
    if shape == "plus":
        a, b = r * 1.2, r * 0.45
        return (f'<path d="M{x - b:.1f} {y - a:.1f}H{x + b:.1f}V{y - b:.1f}H{x + a:.1f}V{y + b:.1f}H{x + b:.1f}V{y + a:.1f}'
                f'H{x - b:.1f}V{y + b:.1f}H{x - a:.1f}V{y - b:.1f}H{x - b:.1f}Z" fill="{color}" {ring}/>')
    if shape == "tridown":
        return f'<path d="M{x:.1f} {y + d:.1f}L{x + d:.1f} {y - d * 0.8:.1f}L{x - d:.1f} {y - d * 0.8:.1f}Z" fill="{color}" {ring}/>'
    return f'<path d="M{x:.1f} {y - d:.1f}L{x + d:.1f} {y + d * 0.8:.1f}L{x - d:.1f} {y + d * 0.8:.1f}Z" fill="{color}" {ring}/>'


def svg(w, h, body):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}" style="{FONT}">'
            f'<rect width="{w}" height="{h}" fill="#ffffff"/>{body}</svg>\n')


def legend(x, y, impls):
    out = []
    for name, color, shape in impls:
        out.append(marker(shape, x + 6, y, color))
        out.append(f'<text x="{x + 18}" y="{y + 4}" font-size="12" fill="{TEXT}">{name}</text>')
        x += 30 + 7.2 * len(name)
    return "".join(out)


def log_axis(x0, x1, lo, hi, y_top, y_bot, ticks):
    """Returns (scale_fn, svg) for a log10 x axis with vertical grid lines."""
    def sx(v):
        return x0 + (math.log10(v) - math.log10(lo)) / (math.log10(hi) - math.log10(lo)) * (x1 - x0)
    out = []
    for v, label in ticks:
        x = sx(v)
        out.append(f'<line x1="{x:.1f}" y1="{y_top}" x2="{x:.1f}" y2="{y_bot}" stroke="{GRID}" stroke-width="1"/>')
        out.append(f'<text x="{x:.1f}" y="{y_bot + 16}" font-size="11" fill="{TEXT2}" text-anchor="middle">{label}</text>')
    return sx, "".join(out)


def timings(m, n):
    w, left, right, top, row = 760, 130, 730, 88, 40
    h = top + row * len(OPS) + 40
    sx, axis = log_axis(left, right, 1, 20000, top - 10, top + row * len(OPS),
                        [(1, "1 ms"), (10, "10 ms"), (100, "100 ms"), (1000, "1 s"), (10000, "10 s")])
    body = [f'<text x="20" y="24" font-size="15" font-weight="600" fill="{TEXT}">Time per full pass, N = {n:,} polygons (log scale, lower is better)</text>',
            legend(20, 48, IMPLS[:4]), legend(20, 68, IMPLS[4:]), axis]
    for i, op in enumerate(OPS):
        yc = top + row * i + row / 2
        body.append(f'<text x="{left - 12}" y="{yc + 4}" font-size="12" fill="{TEXT}" text-anchor="end">{OP_LABEL[op]}</text>')
        for j, (name, color, shape) in enumerate(IMPLS):
            v = m.get((n, op, name))
            if v is not None:
                body.append(marker(shape, sx(v), yc + (j - 3.5) * 4.5, color))
    return svg(w, h, "".join(body))


def ratio_panel(y0, title, rows, color, shape, lo, hi, ticks, ref_label):
    left, right, row = 130, 690, 32
    y_bot = y0 + 30 + row * len(rows)
    sx, axis = log_axis(left, right, lo, hi, y0 + 22, y_bot, ticks)
    out = [f'<text x="20" y="{y0 + 10}" font-size="13" font-weight="600" fill="{TEXT}">{title}</text>', axis,
           f'<line x1="{sx(1):.1f}" y1="{y0 + 22}" x2="{sx(1):.1f}" y2="{y_bot}" stroke="{TEXT2}" stroke-width="1.5" stroke-dasharray="4 3"/>',
           f'<text x="{sx(1) + 4:.1f}" y="{y0 + 34}" font-size="11" fill="{TEXT2}">{ref_label}</text>']
    for i, (op, v) in enumerate(rows):
        yc = y0 + 30 + row * i + row / 2
        out.append(f'<text x="{left - 12}" y="{yc + 4}" font-size="12" fill="{TEXT}" text-anchor="end">{OP_LABEL[op]}</text>')
        out.append(f'<line x1="{sx(1):.1f}" y1="{yc}" x2="{sx(v):.1f}" y2="{yc}" stroke="{color}" stroke-width="2"/>')
        out.append(marker(shape, sx(v), yc, color))
        lx, anchor = (sx(v) - 12, "end") if v < 1 else (sx(v) + 12, "start")
        out.append(f'<text x="{lx:.1f}" y="{yc + 4}" font-size="11" fill="{TEXT}" text-anchor="{anchor}">{v:.2f}×</text>')
    return out, y_bot + 30


def ratios(m, n):
    bind = [(op, m[(n, op, "hare-geos")] / m[(n, op, "rust-geos")]) for op in OPS]
    nat = [(op, m[(n, op, "hare-native")] / m[(n, op, "rust-geo")]) for op in OPS if (n, op, "hare-native") in m]
    a, y = ratio_panel(20, f"A. Binding cost: hare-geos time ÷ rust-geos time (N = {n:,})", bind,
                       "#00b894", "diamond", 0.8, 1.25, [(0.8, "0.8×"), (0.9, "0.9×"), (1, "1×"), (1.1, "1.1×"), (1.2, "1.2×")],
                       "same speed")
    b, y = ratio_panel(y + 10, f"B. Native port: hare-native time ÷ rust-geo time (N = {n:,})", nat,
                       "#f2a600", "triangle", 0.8, 25, [(1, "1×"), (2, "2×"), (5, "5×"), (10, "10×"), (20, "20×")],
                       "same speed")
    return svg(760, int(y), "".join(a + b))


def mojo(m, n):
    """Mojo against Rust geo (with and without bounds checks) and against GEOS."""
    def rows(imp, ref):
        return [(op, m[(n, op, imp)] / m[(n, op, ref)]) for op in OPS if (n, op, imp) in m]
    ticks = [(0.2, "0.2×"), (0.5, "0.5×"), (1, "1×"), (2, "2×"), (5, "5×")]
    a, y = ratio_panel(20, f"A. mojo-native (bounds checks on) time ÷ rust-geo time (N = {n:,})",
                       rows("mojo-native", "rust-geo"), "#ee7fac", "tridown", 0.15, 6, ticks, "same speed")
    b, y = ratio_panel(y + 10, f"B. mojo-unchecked (bounds checks off) time ÷ rust-geo time (N = {n:,})",
                       rows("mojo-unchecked", "rust-geo"), "#008a17", "plus", 0.15, 6, ticks, "same speed")
    c, y = ratio_panel(y + 10, f"C. mojo-native time ÷ GEOS time (rust-geos, N = {n:,})",
                       rows("mojo-native", "rust-geos"), "#ee7fac", "tridown", 0.05, 6,
                       [(0.1, "0.1×"), (0.2, "0.2×"), (0.5, "0.5×"), (1, "1×"), (2, "2×"), (5, "5×")], "same speed")
    d, y = ratio_panel(y + 10, f"D. mojo-simd time ÷ rust-geo time (N = {n:,})",
                       rows("mojo-simd", "rust-geo"), "#6a4ce2", "x", 0.15, 6, ticks, "same speed")
    return svg(760, int(y), "".join(a + b + c + d))


def inko(m, n):
    """Inko against Rust geo, against safe Mojo and against GEOS."""
    def rows(imp, ref):
        return [(op, m[(n, op, imp)] / m[(n, op, ref)]) for op in OPS if (n, op, imp) in m]
    ticks = [(0.1, "0.1×"), (0.2, "0.2×"), (0.5, "0.5×"), (1, "1×"), (2, "2×"), (5, "5×"), (10, "10×")]
    a, y = ratio_panel(20, f"A. inko-native time ÷ rust-geo time (N = {n:,})",
                       rows("inko-native", "rust-geo"), "#ec4647", "ring", 0.05, 25, ticks + [(20, "20×")], "same speed")
    b, y = ratio_panel(y + 10, f"B. inko-native time ÷ mojo-native time (both with bounds checks, N = {n:,})",
                       rows("inko-native", "mojo-native"), "#ec4647", "ring", 0.05, 25, ticks + [(20, "20×")], "same speed")
    c, y = ratio_panel(y + 10, f"C. inko-native time ÷ GEOS time (rust-geos, N = {n:,})",
                       rows("inko-native", "rust-geos"), "#ec4647", "ring", 0.05, 25, ticks + [(20, "20×")], "same speed")
    return svg(760, int(y), "".join(a + b + c))


def records(path):
    buf, i, out = Path(path).read_bytes(), 0, []
    while i < len(buf):
        (k,) = struct.unpack_from("<I", buf, i)
        out.append(buf[i + 4:i + 4 + k])
        i += 4 + k
    return out


def ring_of(wkb):
    (k,) = struct.unpack_from("<I", wkb, 9)
    return [struct.unpack_from("<dd", wkb, 13 + 16 * j) for j in range(k)]


def inside(ring, x, y):
    c = False
    for (xa, ya), (xb, yb) in zip(ring, ring[1:]):
        if (ya > y) != (yb > y) and x < xa + (y - ya) * (xb - xa) / (yb - ya):
            c = not c
    return c


def sample(data_dir, count=4):
    polys = [ring_of(w) for w in records(Path(data_dir) / "polys.bin")]
    pts_all = records(Path(data_dir) / "points.bin")
    per = len(pts_all) // len(polys)
    rings = polys[:count]
    pts = [(struct.unpack_from("<dd", w, 5), i) for i in range(count) for w in pts_all[i * per:(i + 1) * per]]
    xs = [p[0] for r in rings for p in r]
    ys = [p[1] for r in rings for p in r]
    w, h, pad = 760, 300, 30
    s = min((w - 2 * pad) / (max(xs) - min(xs)), (h - 2 * pad - 30) / (max(ys) - min(ys)))
    ox, oy = pad - min(xs) * s, h - pad + min(ys) * s
    tx = lambda p: (ox + p[0] * s, oy - p[1] * s)
    body = [f'<text x="20" y="24" font-size="15" font-weight="600" fill="{TEXT}">First {count} polygons and their {per} test points each</text>']
    for r in rings:
        d = "M" + "L".join(f"{x:.1f} {y:.1f}" for x, y in map(tx, r)) + "Z"
        body.append(f'<path d="{d}" fill="#257de0" fill-opacity="0.12" stroke="#257de0" stroke-width="2" stroke-linejoin="round"/>')
    for (p, i) in pts:
        x, y = tx(p)
        hit = inside(rings[i], *p)
        body.append(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{2.2 if hit else 1.8}" fill="{TEXT if hit else "#b3b3b3"}"/>')
    body.append(f'<circle cx="560" cy="20" r="2.4" fill="{TEXT}"/><text x="568" y="24" font-size="12" fill="{TEXT}">inside its polygon</text>')
    body.append(f'<circle cx="560" cy="38" r="2" fill="#b3b3b3"/><text x="568" y="42" font-size="12" fill="{TEXT}">outside</text>')
    return svg(w, h, "".join(body))


def box(x, y, w, h, title, sub, color):
    return (f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="6" fill="#ffffff" stroke="{color}" stroke-width="2"/>'
            f'<text x="{x + w / 2}" y="{y + h / 2 - 3}" font-size="13" font-weight="600" fill="{TEXT}" text-anchor="middle">{title}</text>'
            f'<text x="{x + w / 2}" y="{y + h / 2 + 14}" font-size="11" fill="{TEXT2}" text-anchor="middle">{sub}</text>')


def arrow(x1, y1, x2, y2):
    return f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="{TEXT2}" stroke-width="1.5" marker-end="url(#a)"/>'


def architecture():
    """Data file -> four benchmark programs -> their geometry engines."""
    defs = (f'<defs><marker id="a" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto">'
            f'<path d="M0 0L10 5L0 10Z" fill="{TEXT2}"/></marker></defs>')
    body = [defs, f'<text x="20" y="24" font-size="15" font-weight="600" fill="{TEXT}">Eight implementations, one data set, one checksum check</text>']
    rows = [50, 110, 170, 230, 290, 350]
    body.append(box(20, 190, 130, 70, "data/N/*.bin", "WKB records", TEXT2))
    boxes = [i for i in IMPLS if i[0] not in ("mojo-unchecked", "mojo-simd")]  # these share mojo-native's box
    for (name, color, _), y in zip(boxes, rows):
        body.append(box(200, y, 150, 50, name, "bench program", color))
        body.append(arrow(150, 225, 198, y + 25))
    # Middle column: binding layers. Right column: engines.
    body.append(box(400, 110, 150, 50, "geos crate", "Rust FFI", "#f47230"))
    body.append(box(400, 170, 150, 50, "geos/ module", "Hare @symbol decls", "#00b894"))
    body.append(box(600, 50, 140, 50, "geo 0.33", "pure Rust", "#257de0"))
    body.append(box(600, 140, 140, 50, "libgeos_c 3.15", "C API over GEOS C++", TEXT2))
    body.append(box(600, 230, 140, 50, "native/ module", "pure Hare", "#f2a600"))
    body.append(box(600, 290, 140, 50, "mojo/native.mojo", "pure Mojo", "#ee7fac"))
    body.append(box(600, 350, 140, 50, "inko/src/native", "pure Inko", "#ec4647"))
    body.append(arrow(350, 375, 598, 375))
    body.append(f'<text x="275" y="422" font-size="11" fill="{TEXT2}" text-anchor="middle">+ mojo-unchecked (bounds checks off) and mojo-simd (SIMD area, point in polygon)</text>')
    body += [arrow(350, 75, 598, 75), arrow(350, 135, 398, 135), arrow(350, 195, 398, 195),
             arrow(550, 135, 598, 160), arrow(550, 195, 598, 172), arrow(350, 255, 598, 255),
             arrow(350, 315, 598, 315)]
    body.append(f'<text x="20" y="442" font-size="12" fill="{TEXT2}">Each program prints impl, op, n, median ms, min ms and a checksum. run.sh compares every checksum with rust-geos.</text>')
    return svg(760, 460, "".join(body))


def main():
    IMG.mkdir(parents=True, exist_ok=True)
    m = medians()
    # Self-check: every implementation has a result for every operation it supports.
    assert all((100000, op, i) in m for op in OPS for i in ("rust-geo", "rust-geos", "hare-geos")), "results.csv is incomplete"
    assert all((100000, op, i) in m for op in OPS[:5] for i in ("hare-native", "mojo-native", "mojo-unchecked")), "native rows missing"
    assert all((100000, op, "mojo-simd") in m for op in ("area", "pip")), "mojo-simd rows missing"
    assert all((100000, op, "inko-native") in m for op in OPS[:5]), "inko-native rows missing"
    (IMG / "architecture.svg").write_text(architecture())
    (IMG / "timings.svg").write_text(timings(m, 100000))
    (IMG / "ratios.svg").write_text(ratios(m, 100000))
    (IMG / "mojo.svg").write_text(mojo(m, 100000))
    (IMG / "inko.svg").write_text(inko(m, 100000))
    if len(sys.argv) > 1:
        (IMG / "sample-data.svg").write_text(sample(sys.argv[1]))
    print("wrote", ", ".join(sorted(p.name for p in IMG.glob("*.svg"))))


if __name__ == "__main__":
    main()
