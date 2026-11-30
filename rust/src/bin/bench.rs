//! bench <geo|geos> <data_dir> <reps>
//! Prints CSV rows: impl,op,n,median_ms,min_ms,checksum

use geobench::{read_records, wkb_to_point, wkb_to_polygon};
use std::hint::black_box;
use std::time::Instant;

const WARMUP: usize = 2;
const BUF: f64 = 0.1;

fn bench(imp: &str, op: &str, n: usize, reps: usize, mut f: impl FnMut() -> f64) {
    for _ in 0..WARMUP {
        black_box(f());
    }
    let mut t = Vec::with_capacity(reps);
    let mut sum = 0.0;
    for _ in 0..reps {
        let s = Instant::now();
        sum = black_box(f());
        t.push(s.elapsed().as_secs_f64() * 1e3);
    }
    t.sort_by(f64::total_cmp);
    println!("{imp},{op},{n},{:.3},{:.3},{sum:.12e}", t[t.len() / 2], t[0]);
}

fn run_geo(polys_wkb: &[Vec<u8>], pts_wkb: &[Vec<u8>], reps: usize) {
    use geo::{Area, BooleanOps, Buffer, Centroid, Contains, ConvexHull};
    let n = polys_wkb.len();
    let per = pts_wkb.len() / n;
    let imp = "rust-geo";
    // black_box the Vec itself: returning only .len() let LLVM skip the coordinate copies.
    bench(imp, "load", n, reps, || black_box(polys_wkb.iter().map(|w| wkb_to_polygon(w)).collect::<Vec<_>>()).len() as f64);
    let polys: Vec<_> = polys_wkb.iter().map(|w| wkb_to_polygon(w)).collect();
    let pts: Vec<_> = pts_wkb.iter().map(|w| wkb_to_point(w)).collect();
    bench(imp, "area", n, reps, || polys.iter().map(|p| p.unsigned_area()).sum());
    bench(imp, "centroid", n, reps, || polys.iter().map(|p| { let c = p.centroid().unwrap(); c.x() + c.y() }).sum());
    bench(imp, "hull", n, reps, || polys.iter().map(|p| p.convex_hull().unsigned_area()).sum());
    bench(imp, "pip", n, reps, || {
        let mut k = 0usize;
        for (i, p) in polys.iter().enumerate() {
            k += pts[i * per..(i + 1) * per].iter().filter(|q| p.contains(*q)).count();
        }
        k as f64
    });
    bench(imp, "intersection", n, reps, || polys.windows(2).map(|w| w[0].intersection(&w[1]).unsigned_area()).sum());
    bench(imp, "buffer", n, reps, || polys.iter().map(|p| p.buffer(BUF).unsigned_area()).sum());
}

fn run_geos(polys_wkb: &[Vec<u8>], pts_wkb: &[Vec<u8>], reps: usize) {
    use geos::{Geom, Geometry};
    let n = polys_wkb.len();
    let per = pts_wkb.len() / n;
    let imp = "rust-geos";
    let load = |v: &[Vec<u8>]| v.iter().map(|w| Geometry::new_from_wkb(w).unwrap()).collect::<Vec<_>>();
    bench(imp, "load", n, reps, || black_box(load(polys_wkb)).len() as f64);
    let polys = load(polys_wkb);
    let pts = load(pts_wkb);
    bench(imp, "area", n, reps, || polys.iter().map(|p| p.area().unwrap()).sum());
    bench(imp, "centroid", n, reps, || {
        polys.iter().map(|p| { let c = p.get_centroid().unwrap(); c.get_x().unwrap() + c.get_y().unwrap() }).sum()
    });
    bench(imp, "hull", n, reps, || polys.iter().map(|p| p.convex_hull().unwrap().area().unwrap()).sum());
    bench(imp, "pip", n, reps, || {
        let mut k = 0usize;
        for (i, p) in polys.iter().enumerate() {
            let pg = p.to_prepared_geom().unwrap();
            k += pts[i * per..(i + 1) * per].iter().filter(|q| pg.contains(*q).unwrap()).count();
        }
        k as f64
    });
    bench(imp, "intersection", n, reps, || polys.windows(2).map(|w| w[0].intersection(&w[1]).unwrap().area().unwrap()).sum());
    bench(imp, "buffer", n, reps, || polys.iter().map(|p| p.buffer(BUF, 8).unwrap().area().unwrap()).sum());
}

fn main() {
    let a: Vec<String> = std::env::args().collect();
    let (imp, dir, reps) = (a[1].as_str(), &a[2], a[3].parse().unwrap());
    let polys = read_records(&format!("{dir}/polys.bin"));
    let pts = read_records(&format!("{dir}/points.bin"));
    match imp {
        "geo" => run_geo(&polys, &pts, reps),
        "geos" => run_geos(&polys, &pts, reps),
        _ => panic!("impl must be geo or geos"),
    }
}
