//! gen <n_polygons> <n_points> <out_dir>
//! Star-shaped 64-vertex polygons on a grid; neighbours i, i+1 overlap.
//! Points are uniform in each polygon's bounding box.

use geobench::{point_wkb, polygon_wkb, write_record};
use std::{f64::consts::TAU, fs::File, io::BufWriter};

const VERTS: usize = 64;
const COLS: usize = 1000;

struct SplitMix(u64);
impl SplitMix {
    fn next(&mut self) -> f64 {
        self.0 = self.0.wrapping_add(0x9E3779B97F4A7C15);
        let mut z = self.0;
        z = (z ^ (z >> 30)).wrapping_mul(0xBF58476D1CE4E5B9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94D049BB133111EB);
        ((z ^ (z >> 31)) >> 11) as f64 / (1u64 << 53) as f64
    }
}

fn main() {
    let a: Vec<String> = std::env::args().collect();
    let (n, m, dir) = (a[1].parse::<usize>().unwrap(), a[2].parse::<usize>().unwrap(), &a[3]);
    assert!(m % n == 0, "n_points must be a multiple of n_polygons");
    let per = m / n;
    let mut rng = SplitMix(42);
    let mut polys = BufWriter::new(File::create(format!("{dir}/polys.bin")).unwrap());
    let mut pts = BufWriter::new(File::create(format!("{dir}/points.bin")).unwrap());
    for i in 0..n {
        let (cx, cy) = ((i % COLS) as f64, (i / COLS) as f64 * 3.0);
        let mut ang: Vec<f64> = (0..VERTS).map(|_| rng.next() * TAU).collect();
        ang.sort_by(f64::total_cmp);
        let mut ring: Vec<(f64, f64)> = ang
            .iter()
            .map(|t| {
                let r = 0.5 + 0.5 * rng.next();
                (cx + r * t.cos(), cy + r * t.sin())
            })
            .collect();
        ring.push(ring[0]);
        write_record(&mut polys, &polygon_wkb(&ring));
        let (x0, x1) = ring.iter().fold((f64::MAX, f64::MIN), |(a, b), p| (a.min(p.0), b.max(p.0)));
        let (y0, y1) = ring.iter().fold((f64::MAX, f64::MIN), |(a, b), p| (a.min(p.1), b.max(p.1)));
        for _ in 0..per {
            write_record(&mut pts, &point_wkb(x0 + (x1 - x0) * rng.next(), y0 + (y1 - y0) * rng.next()));
        }
    }
}
