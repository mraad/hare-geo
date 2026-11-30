//! Shared data format: a sequence of [u32 LE length][WKB] records.
//! WKB is little-endian Point (type 1) or single-ring Polygon (type 3).

use std::io::Write;

pub fn read_records(path: &str) -> Vec<Vec<u8>> {
    let buf = std::fs::read(path).unwrap_or_else(|e| panic!("{path}: {e}"));
    let mut out = Vec::new();
    let mut i = 0;
    while i < buf.len() {
        let n = u32::from_le_bytes(buf[i..i + 4].try_into().unwrap()) as usize;
        out.push(buf[i + 4..i + 4 + n].to_vec());
        i += 4 + n;
    }
    out
}

pub fn write_record(w: &mut impl Write, wkb: &[u8]) {
    w.write_all(&(wkb.len() as u32).to_le_bytes()).unwrap();
    w.write_all(wkb).unwrap();
}

pub fn point_wkb(x: f64, y: f64) -> Vec<u8> {
    let mut b = vec![1u8];
    b.extend(1u32.to_le_bytes());
    b.extend(x.to_le_bytes());
    b.extend(y.to_le_bytes());
    b
}

/// `ring` must be closed (first == last).
pub fn polygon_wkb(ring: &[(f64, f64)]) -> Vec<u8> {
    let mut b = vec![1u8];
    b.extend(3u32.to_le_bytes());
    b.extend(1u32.to_le_bytes());
    b.extend((ring.len() as u32).to_le_bytes());
    for &(x, y) in ring {
        b.extend(x.to_le_bytes());
        b.extend(y.to_le_bytes());
    }
    b
}

fn f64_at(b: &[u8], i: usize) -> f64 {
    f64::from_le_bytes(b[i..i + 8].try_into().unwrap())
}

fn u32_at(b: &[u8], i: usize) -> u32 {
    u32::from_le_bytes(b[i..i + 4].try_into().unwrap())
}

/// Minimal WKB reader for the two shapes this benchmark writes.
pub fn wkb_to_point(b: &[u8]) -> geo::Point<f64> {
    assert!(b[0] == 1 && u32_at(b, 1) == 1, "not a LE WKB point");
    geo::Point::new(f64_at(b, 5), f64_at(b, 13))
}

pub fn wkb_to_polygon(b: &[u8]) -> geo::Polygon<f64> {
    assert!(b[0] == 1 && u32_at(b, 1) == 3 && u32_at(b, 5) == 1, "not a LE single-ring WKB polygon");
    let n = u32_at(b, 9) as usize;
    let coords: Vec<geo::Coord<f64>> = (0..n)
        .map(|k| geo::coord! { x: f64_at(b, 13 + 16 * k), y: f64_at(b, 21 + 16 * k) })
        .collect();
    geo::Polygon::new(geo::LineString::new(coords), vec![])
}

#[cfg(test)]
mod tests {
    use super::*;
    use geo::Area;

    #[test]
    fn wkb_roundtrip() {
        let sq = [(0.0, 0.0), (2.0, 0.0), (2.0, 2.0), (0.0, 2.0), (0.0, 0.0)];
        assert_eq!(wkb_to_polygon(&polygon_wkb(&sq)).unsigned_area(), 4.0);
        assert_eq!(wkb_to_point(&point_wkb(1.5, -2.0)), geo::Point::new(1.5, -2.0));
        let mut buf = Vec::new();
        write_record(&mut buf, &point_wkb(3.0, 4.0));
        let p = std::env::temp_dir().join("geobench_rec_test.bin");
        std::fs::write(&p, &buf).unwrap();
        let recs = read_records(p.to_str().unwrap());
        assert_eq!(recs, vec![point_wkb(3.0, 4.0)]);
    }
}
