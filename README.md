# hare-geo

> **This is an experiment.** It is not a library for production use. The code measures one question: how does the Hare language perform on 2D geometry work, compared with Rust? The results apply to one machine and one synthetic data set.

## 1. Summary

This project compares four implementations of the same geometry operations:

- Two implementations use Hare.
- Two implementations use Rust.

| Implementation | Language | Geometry engine |
|---|---|---|
| `rust-geo` | Rust | `geo` 0.33 crate. Pure Rust. |
| `rust-geos` | Rust | `geos` 11.3 crate → GEOS C library 3.15.1. |
| `hare-geos` | Hare | Hare binding in `geos/` → GEOS C library 3.15.1. |
| `hare-native` | Hare | Small native port in `native/`. Pure Hare. |

The main results:

1. The Hare binding to GEOS adds almost no cost. It runs at the same speed as the Rust binding.
2. The Rust `geo` crate is faster than GEOS for most operations. GEOS is faster only for buffer.
3. Native Hare code is 1.0× to 2.4× slower than Rust for simple floating-point loops.
4. Native Hare code is 7× to 16× slower when it uses generic or byte-level code.

![Four implementations read the same data. Two use GEOS through a binding. One uses geo. One uses native Hare.](docs/img/architecture.svg)

## 2. Terms

| Term | Meaning |
|---|---|
| GEOS | A C++ library for 2D geometry. It supplies a C API, `libgeos_c`. PostGIS, QGIS and Shapely use it. |
| `geo` | The main pure-Rust geometry crate from the georust project. |
| Hare | A small systems programming language. It uses the qbe compiler backend. Version 0.26 is in use here. |
| qbe | A small compiler backend. It does less optimization than LLVM. It does not make vector (SIMD) instructions. |
| Binding | Code that lets one language call a library written in a different language. |
| WKB | Well-Known Binary. A standard binary format for geometry. |
| Pass | One run of one operation over all polygons in the data set. |
| Checksum | One number from each pass, for example the sum of all areas. It shows that two implementations calculate the same result. |

## 3. Scope

A full port of GEOS to Hare is not part of this experiment. GEOS has approximately 300,000 lines of C++. The experiment uses two smaller parts:

- **Binding.** Hare calls the GEOS C API for every operation. This part measures the cost of the binding.
- **Native port.** Five simple algorithms are written in Hare. This part measures the speed of Hare code.

The native port has these algorithms:

| Algorithm | Method |
|---|---|
| WKB read | Reads little-endian Point and single-ring Polygon records. |
| Area | Shoelace formula. |
| Centroid | Area-weighted formula. Coordinates are shifted to the first vertex for accuracy. |
| Convex hull | Andrew's monotone chain. The result is the hull area. |
| Point in polygon | Crossing-number (ray casting) test. |

The native port does not have intersection or buffer. These operations need robust overlay algorithms. A port of these algorithms is a large task.

## 4. Data

The generator `rust/src/bin/gen.rs` makes the data. It uses a fixed seed. Each run makes the same data.

- **Polygons.** Each polygon is star-shaped and has 64 vertices. The generator sorts random angles around a center. This makes a ring with no self-intersections.
- **Grid.** The polygons are in rows of 1,000. Polygon *i* and polygon *i*+1 overlap. The intersection operation always has work to do.
- **Points.** There are 1,000,000 points in total. Each polygon has its own points, at uniform random positions in its bounding box.
- **Sizes.** The experiment uses N = 10,000 and N = 100,000 polygons. With N = 10,000, each polygon has 100 points. With N = 100,000, each polygon has 10 points.
- **File format.** Each file is a sequence of records. Each record is a 4-byte little-endian length, then WKB bytes.

![The first four polygons overlap their neighbours. Dark points are inside their polygon. Gray points are outside.](docs/img/sample-data.svg)

## 5. Operations

Each implementation runs each operation that it supports. Each operation produces a checksum.

| Operation | What it does | Checksum | rust-geo | rust-geos | hare-geos | hare-native |
|---|---|---|:-:|:-:|:-:|:-:|
| load | Reads all polygons from WKB. | polygon count | ✔ | ✔ | ✔ | ✔ |
| area | Calculates the area of each polygon. | sum of areas | ✔ | ✔ | ✔ | ✔ |
| centroid | Calculates the centroid of each polygon. | sum of x + y | ✔ | ✔ | ✔ | ✔ |
| convex hull | Calculates the convex hull of each polygon. | sum of hull areas | ✔ | ✔ | ✔ | ✔ |
| point in polygon | Tests each point against its polygon. | count of points inside | ✔ | ✔ | ✔ | ✔ |
| intersection | Intersects polygon *i* with polygon *i*+1. | sum of areas | ✔ | ✔ | ✔ | — |
| buffer 0.1 | Buffers each polygon by 0.1 units. | sum of areas | ✔ | ✔ | ✔ | — |

Notes:

- GEOS point in polygon uses a prepared geometry. This is the recommended GEOS method for repeated tests on one polygon.
- GEOS buffer uses 8 segments for each quarter circle. The `geo` buffer uses its own arc approximation. Its areas are different by approximately 1 part in 50,000.

## 6. Method

The method is the same for each implementation:

1. The program loads the data files into memory.
2. The program does 2 warm-up passes of an operation.
3. The program does 10 timed passes of the operation.
4. The program records the median time and the minimum time.
5. `run.sh` repeats steps 1 to 4 three times (three rounds).
6. The result tables show the median of the three round medians.

Conditions:

- All programs use one thread.
- Rust builds use `--release` with fat LTO and one codegen unit.
- Hare builds use `hare build -R` (release mode).
- `run.sh` compares each checksum with the `rust-geos` checksum. The tolerance is 1e-9 (relative). For intersection, it is 1e-6. For `geo` buffer, it is 1e-3.
- If one checksum is different, `run.sh` stops with a non-zero exit code.

## 7. Results

**Test machine:** Apple-silicon Mac, OrbStack virtual machine, Arch Linux ARM (aarch64), 15 CPUs, 31 GB of memory.
**Software:** Hare 0.26.0.1, harec 0.26.0, qbe 1.3, Rust 1.100, GEOS 3.15.1.

All checksums agree across the four implementations. The raw data is in [`results.csv`](results.csv).

![Time for each operation at N = 100,000, log scale. rust-geos and hare-geos are at the same position for each operation.](docs/img/timings.svg)

### 7.1 N = 10,000 polygons

Time in ms for one pass. Lower is better.

| Operation | rust-geo | rust-geos | hare-geos | hare-native |
|---|---:|---:|---:|---:|
| load (WKB) | 0.39 | 6.41 | 6.68 | 8.14 |
| area | 0.29 | 0.34 | 0.39 | 0.68 |
| centroid | 0.76 | 6.90 | 6.59 | 0.76 |
| convex hull | 14.1 | 40.3 | 39.9 | 95.7 |
| point in polygon | 69.0 | 107.5 | 110.8 | 129.9 |
| intersection | 225 | 587 | 590 | — |
| buffer 0.1 | 1127 | 948 | 955 | — |

### 7.2 N = 100,000 polygons

Time in ms for one pass. Lower is better.

| Operation | rust-geo | rust-geos | hare-geos | hare-native |
|---|---:|---:|---:|---:|
| load (WKB) | 5.0 | 71.8 | 71.3 | 81.9 |
| area | 2.84 | 3.56 | 3.90 | 6.84 |
| centroid | 7.40 | 66.6 | 68.4 | 7.64 |
| convex hull | 137 | 402 | 397 | 947 |
| point in polygon | 70.2 | 257 | 261 | 132 |
| intersection | 2247 | 5926 | 5904 | — |
| buffer 0.1 | 11242 | 9500 | 9465 | — |

### 7.3 Ratios

Panel A compares the two GEOS bindings. A value of 1× means the same speed.
Panel B compares native Hare with native Rust. A value of 2× means that Hare takes twice the time.

![Panel A: hare-geos is between 0.99× and 1.09× of rust-geos. Panel B: hare-native is between 1.03× and 16.34× of rust-geo.](docs/img/ratios.svg)

## 8. Findings

### 8.1 The Hare binding adds almost no cost

- `hare-geos` and `rust-geos` are within 1% of each other for 5 of 7 operations.
- The largest difference is for area: 9%. Area is the fastest GEOS call, approximately 35 ns. The extra cost is approximately 4 ns for each call.
- For heavy operations, the time is in GEOS. The calling language has no measurable effect.

### 8.2 Rust `geo` is faster than GEOS for most operations

- Intersection: `geo` is 2.6× faster.
- Convex hull: `geo` is 2.9× faster.
- WKB load: `geo` is 14× faster. GEOS makes a full geometry object for each polygon.
- Buffer: GEOS is 1.2× faster.
- Centroid through GEOS is 9× slower than a native loop. Each GEOS call makes a new point geometry, then the caller deletes it.

### 8.3 Native Hare is near Rust for simple loops

- Centroid: Hare is 1.03× the time of Rust.
- Point in polygon: Hare is 1.9× the time of Rust.
- Area: Hare is 2.4× the time of Rust.

These loops use only floating-point arithmetic on a slice. qbe makes direct code for them. LLVM does more optimization, for example loop unrolling and vector instructions.

### 8.4 Native Hare is slow for generic and byte-level code

- Convex hull: Hare is 6.9× the time of Rust. Hare's `sort::sort` calls the compare function through a pointer for each comparison. Rust inlines the compare function into the sort.
- WKB load: Hare is 16× the time of Rust. Hare reads each `f64` through calls to `endian::legetu64` and `math::f64frombits`. qbe does not inline these calls. Rust reads each `f64` with one load instruction.

### 8.5 A prepared geometry has a fixed cost

- At N = 100,000, each polygon has only 10 points.
- GEOS spends most of the point-in-polygon time to prepare each polygon.
- The GEOS time increases from 107 ms (N = 10,000) to 257 ms (N = 100,000), for the same 1,000,000 points.
- The simple Hare crossing test is faster in this case: 132 ms.

### 8.6 Conclusion

- A Hare binding to GEOS is small (approximately 170 lines) and fast. Use it for geometry work in Hare.
- A larger native Hare port is not recommended. It is slower than GEOS and `geo`. It does not have their robust overlay, buffer and predicate algorithms.
- For the best speed, use Rust `geo`.

## 9. How the Hare binding works

Hare calls a C function through a declaration with the `@symbol` attribute and no function body. The file `geos/ffi.ha` declares the GEOS functions:

```hare
export type context = opaque;
export type geom = opaque;

export @symbol("GEOS_init_r") fn init_r() nullable *context;
export @symbol("GEOSGeomFromWKB_buf_r") fn geom_from_wkb_buf_r(
	ctx: *context,
	wkb: *const u8,
	sz: size,
) nullable *geom;
export @symbol("GEOSArea_r") fn area_r(ctx: *context, g: *const geom, out: *f64) int;
```

The binding uses the reentrant GEOS API (the `_r` functions). Each function takes a context handle.

The file `geos/geos.ha` adds checked wrappers:

- A NULL return becomes a Hare error.
- A return value of 0 (exception) becomes a Hare error.
- The error contains the last GEOS error message.

```hare
export type error = !str;

export fn area(ctx: *context, g: *const geom) (f64 | error) = {
	let a = 0.0;
	if (area_r(ctx, g, &a) == 0) return fail();
	return a;
};
```

GEOS sends error messages to a callback. The callback type `GEOSMessageHandler_r` is not variadic. Thus a Hare function can be the callback:

```hare
fn on_error(msg: *const c::char, userdata: nullable *opaque) void = {
	free(lasterr);
	lasterr = match (strings::dup(c::tostr_unsafe(msg))) {
	case let s: str =>
		yield s;
	case nomem =>
		yield "";
	};
};
```

Hare has no closures. The benchmark program `cmd/bench/main.ha` keeps its state in module-level variables. It gives each operation to the timer as a function pointer.

## 10. Reproduce the results

### 10.1 Requirements

- Linux on aarch64 or x86_64.
- Hare 0.26 (`hare`, `harec`, `qbe`).
- A C compiler (`gcc`) for linking.
- GEOS with `libgeos_c`. The tests used GEOS 3.15.1.
- Rust 1.85 or later with `cargo`.
- Approximately 2 GB of free disk space.

### 10.2 Install the packages (Arch Linux)

1. Install the packages:

   ```sh
   sudo pacman -S hare geos rust pkgconf
   ```

### 10.3 Get the code

1. Clone the repository:

   ```sh
   git clone https://github.com/mraad/hare-geo.git
   ```

2. Go to the project directory:

   ```sh
   cd hare-geo
   ```

### 10.4 Run the tests

1. Run the tests for the Hare binding:

   ```sh
   LDFLAGS=-no-pie hare test -lgeos_c geos
   ```

2. Run the tests for the native Hare port:

   ```sh
   hare test native
   ```

3. Run the Rust tests:

   ```sh
   (cd rust && cargo test)
   ```

### 10.5 Run the benchmark

1. Do a quick check with 1 round, 3 passes and 1,000 polygons:

   ```sh
   ./run.sh 1 3 1000
   ```

2. Make sure that the last line is `all checksums agree`.
3. Run the full benchmark (3 rounds, 10 passes, N = 10,000 and N = 100,000):

   ```sh
   ./run.sh
   ```

   The full benchmark takes approximately 1 hour.

4. Read the results in `results.csv`.

### 10.6 Draw the figures

1. Run the figure script with the data directory:

   ```sh
   python3 docs/make_figures.py data/10000
   ```

The script uses only the Python standard library. It writes SVG files to `docs/img/`.

### 10.7 Link Hare with a C library on Arch Linux

The Arch Linux `gcc` makes position-independent executables (PIE) by default. `harec` does not make position-independent code. The linker then stops with this error:

```
relocation R_AARCH64_ADR_PREL_PG_HI21 against symbol `environ@@GLIBC_2.17'
which may bind externally can not be used when making a shared object
```

To prevent this error, set `LDFLAGS=-no-pie` for each `hare build` or `hare test` command that uses `-l`. `run.sh` does this.

## 11. Project layout

| Path | Contents |
|---|---|
| `geos/ffi.ha` | `@symbol` declarations for the GEOS C API. |
| `geos/geos.ha` | Checked wrappers, error callback, tests. |
| `native/native.ha` | Native Hare port: WKB read, area, centroid, convex hull, point in polygon, tests. |
| `cmd/bench/main.ha` | Hare benchmark program for `hare-geos` and `hare-native`. |
| `rust/src/lib.rs` | Record format and WKB reader for Rust. |
| `rust/src/bin/gen.rs` | Data generator. |
| `rust/src/bin/bench.rs` | Rust benchmark program for `rust-geo` and `rust-geos`. |
| `run.sh` | Builds, generates data, runs all implementations, compares checksums. |
| `results.csv` | Raw results from the run in section 7. |
| `docs/make_figures.py` | Draws the figures in `docs/img/`. |

## 12. Limits

- **Compiler difference.** Hare uses qbe. Rust uses LLVM. The native comparison measures the compiler as much as the language.
- **Virtual machine.** OrbStack cannot pin a process to one CPU. The method uses medians to decrease the effect of noise.
- **Synthetic data.** Real data has holes, multipolygons and very different vertex counts. The results can be different for real data.
- **Not measured.** Spatial index joins (GEOS STRtree and `rstar`), multithreading and memory use.
- **Versions.** Hare is not at version 1.0. The language and standard library can change.

## 13. License

This project uses the MIT License. See [`LICENSE`](LICENSE).
