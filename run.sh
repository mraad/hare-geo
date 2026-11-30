#!/usr/bin/env bash
# Usage: ./run.sh [rounds] [reps] [n_polygons...]   (defaults: 3 10 10000 100000)
# Builds all eight implementations, generates data, runs every round,
# writes results.csv and exits non-zero if any checksum disagrees.
set -euo pipefail
cd "$(dirname "$0")"
ROUNDS=${1:-3}; REPS=${2:-10}; shift $(( $# > 2 ? 2 : $# )) || true
SIZES=("${@:-10000 100000}"); SIZES=(${SIZES[@]})
POINTS=1000000

(cd rust && cargo build --release -q)
# Arch's gcc links PIE by default; harec output is not position independent.
LDFLAGS=-no-pie hare build -R -lgeos_c -o bench-hare cmd/bench
RB=rust/target/release
MOJO=${MOJO:-$HOME/mojo-env/bin/mojo}
"$MOJO" build -I mojo -o bench-mojo mojo/bench.mojo
"$MOJO" build -I mojo -D ASSERT=none -o bench-mojo-unchecked mojo/bench.mojo
INKO=${INKO:-$HOME/.local/bin/inko}
(cd inko && "$INKO" build --release src/bench.inko)

echo "round,impl,op,n,median_ms,min_ms,checksum" > results.csv
for n in "${SIZES[@]}"; do
	mkdir -p "data/$n"
	[ -s "data/$n/polys.bin" ] || "$RB/gen" "$n" "$POINTS" "data/$n"
	for r in $(seq "$ROUNDS"); do
		for cmd in "$RB/bench geo" "$RB/bench geos" "./bench-hare geos" "./bench-hare native" "./bench-mojo" "./bench-mojo-unchecked" "inko/build/release/bench"; do
			echo ">> n=$n round=$r $cmd" >&2
			$cmd "data/$n" "$REPS" | sed "s/^/$r,/" >> results.csv
		done
	done
done

# Checksums: rust-geos is the reference. Buffer from geo uses a different
# arc approximation than GEOS, so it gets a looser tolerance.
awk -F, 'NR > 1 && $2 == "rust-geos" { ref[$3 "," $4] = $7 }
NR > 1 { rows[NR] = $0 }
END {
	bad = 0
	for (i in rows) {
		split(rows[i], f, ",")
		r = ref[f[3] "," f[4]]
		tol = (f[3] == "intersection") ? 1e-6 : (f[3] == "buffer") ? ((f[2] == "rust-geo") ? 1e-3 : 1e-9) : 1e-9
		d = (r == 0) ? f[7] - r : (f[7] - r) / r
		if (d < 0) d = -d
		if (d > tol) { printf "CHECKSUM MISMATCH %s vs ref %s (rel %.2e)\n", rows[i], r, d; bad = 1 }
	}
	exit bad
}' results.csv && echo "all checksums agree" >&2
