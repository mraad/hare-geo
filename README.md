# hare-geo

> **This is an experiment.** It is not a library for production use. The code measures one question: how do the Hare and Mojo languages perform on 2D geometry work, compared with Rust and with GEOS? The results apply to one machine and one synthetic data set.

## 1. Summary

This project compares six implementations of the same geometry operations:

- Two implementations use Rust.
- Two implementations use Hare.
- Two implementations use Mojo. They are the same code, built with and without bounds checks.

| Implementation | Language | Geometry engine |
|---|---|---|
| `rust-geo` | Rust | `geo` 0.33 crate. Pure Rust. |
| `rust-geos` | Rust | `geos` 11.3 crate → GEOS C library 3.15.1. |
| `hare-geos` | Hare | Hare binding in `geos/` → GEOS C library 3.15.1. |
| `hare-native` | Hare | Small native port in `native/`. Pure Hare. |
| `mojo-native` | Mojo | Small native port in `mojo/`. Pure Mojo. Default build: bounds checks on. |
| `mojo-unchecked` | Mojo | The same code as `mojo-native`. Built with `-D ASSERT=none`: bounds checks off. |

The main results:

1. The Hare binding to GEOS adds almost no cost. It runs at the same speed as the Rust binding.
2. The Rust `geo` crate is faster than GEOS for most operations. GEOS is faster only for buffer.
3. Native Hare code takes 1.0× to 2.3× the Rust time for simple floating-point loops, and 6.5× to 12× for generic or byte-level code.
4. Native Mojo code with the default bounds checks takes 1.1× to 1.3× the Rust time for four of five operations. Area takes 2.9×.
5. Without bounds checks, native Mojo is faster than Rust for area, centroid and point in polygon (0.58× to 0.81× the Rust time). The cause is less work for each vertex, not faster code. No safe Mojo loop form removes the bounds checks.
6. Native Mojo is faster than GEOS for load, centroid, convex hull and point in polygon.

![Six implementations read the same data. Two use GEOS through a binding. One uses geo. One uses native Hare. Two use native Mojo.](docs/img/architecture.svg)

## 2. Terms

| Term | Meaning |
|---|---|
| GEOS | A C++ library for 2D geometry. It supplies a C API, `libgeos_c`. PostGIS, QGIS and Shapely use it. |
| `geo` | The main pure-Rust geometry crate from the georust project. |
| Hare | A small systems programming language. It uses the qbe compiler backend. Version 0.26 is in use here. |
| qbe | A small compiler backend. It does less optimization than LLVM. It does not make vector (SIMD) instructions. |
| Mojo | A systems programming language with Python syntax. The compiler checks ownership. It has no garbage collector. It compiles through MLIR and LLVM. Version 1.2.0 is in use here. |
| Bounds check | A run-time test that an index is inside a list. Mojo does these tests by default. The build option `-D ASSERT=none` removes them. |
| Binding | Code that lets one language call a library written in a different language. |
| WKB | Well-Known Binary. A standard binary format for geometry. |
| Pass | One run of one operation over all polygons in the data set. |
| Checksum | One number from each pass, for example the sum of all areas. It shows that two implementations calculate the same result. |

## 3. Scope

A full port of GEOS is not part of this experiment. GEOS has approximately 300,000 lines of C++. The experiment uses two smaller parts:

- **Binding.** Hare calls the GEOS C API for every operation. This part measures the cost of the binding.
- **Native port.** Five simple algorithms are written in Hare and in Mojo. This part measures the speed of each language. GEOS and Rust `geo` are the references.

Mojo has no GEOS binding in this experiment. The Hare results show that a binding costs almost nothing. A Mojo binding would measure GEOS again.

The native ports have these algorithms:

| Algorithm | Method |
|---|---|
| WKB read | Reads little-endian Point and single-ring Polygon records. |
| Area | Shoelace formula. |
| Centroid | Area-weighted formula. Coordinates are shifted to the first vertex for accuracy. |
| Convex hull | Andrew's monotone chain. The result is the hull area. |
| Point in polygon | Crossing-number (ray casting) test. |

The native ports do not have intersection or buffer. These operations need robust overlay algorithms. A port of these algorithms is a large task.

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

| Operation | What it does | Checksum | rust-geo | rust-geos | hare-geos | hare-native | mojo-native, mojo-unchecked |
|---|---|---|:-:|:-:|:-:|:-:|:-:|
| load | Reads all polygons from WKB. | polygon count | ✔ | ✔ | ✔ | ✔ | ✔ |
| area | Calculates the area of each polygon. | sum of areas | ✔ | ✔ | ✔ | ✔ | ✔ |
| centroid | Calculates the centroid of each polygon. | sum of x + y | ✔ | ✔ | ✔ | ✔ | ✔ |
| convex hull | Calculates the convex hull of each polygon. | sum of hull areas | ✔ | ✔ | ✔ | ✔ | ✔ |
| point in polygon | Tests each point against its polygon. | count of points inside | ✔ | ✔ | ✔ | ✔ | ✔ |
| intersection | Intersects polygon *i* with polygon *i*+1. | sum of areas | ✔ | ✔ | ✔ | — | — |
| buffer 0.1 | Buffers each polygon by 0.1 units. | sum of areas | ✔ | ✔ | ✔ | — | — |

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
- Mojo builds use `mojo build`. The default optimization level is 3. The default target is the host CPU. `mojo-unchecked` adds `-D ASSERT=none`.
- `run.sh` compares each checksum with the `rust-geos` checksum. The tolerance is 1e-9 (relative). For intersection, it is 1e-6. For `geo` buffer, it is 1e-3.
- If one checksum is different, `run.sh` stops with a non-zero exit code.

## 7. Results

**Test machine:** Apple-silicon Mac, OrbStack virtual machine, Arch Linux ARM (aarch64), 15 CPUs, 31 GB of memory.
**Software:** Hare 0.26.0.1, harec 0.26.0, qbe 1.3, Rust 1.100, GEOS 3.15.1, Mojo 1.2.0.

All checksums agree across the six implementations. The raw data is in [`results.csv`](results.csv). All six implementations ran in the same `run.sh` run.

![Time for each operation at N = 100,000, log scale. rust-geos and hare-geos are at the same position for each operation. mojo-unchecked is the fastest for area, centroid and point in polygon.](docs/img/timings.svg)

### 7.1 N = 10,000 polygons

Time in ms for one pass. Lower is better.

| Operation | rust-geo | rust-geos | hare-geos | hare-native | mojo-native | mojo-unchecked |
|---|---:|---:|---:|---:|---:|---:|
| load (WKB) | 0.38 | 7.14 | 7.12 | 8.38 | 0.76 | 0.77 |
| area | 0.30 | 0.37 | 0.40 | 0.71 | 0.86 | 0.24 |
| centroid | 0.77 | 6.97 | 7.44 | 0.79 | 0.87 | 0.46 |
| convex hull | 14.6 | 41.7 | 41.8 | 97.8 | 18.7 | 16.2 |
| point in polygon | 73.5 | 114 | 115 | 134 | 95.7 | 49.8 |
| intersection | 238 | 627 | 622 | — | — | — |
| buffer 0.1 | 1202 | 997 | 993 | — | — | — |

### 7.2 N = 100,000 polygons

Time in ms for one pass. Lower is better.

| Operation | rust-geo | rust-geos | hare-geos | hare-native | mojo-native | mojo-unchecked |
|---|---:|---:|---:|---:|---:|---:|
| load (WKB) | 6.66 | 73.6 | 74.0 | 81.7 | 8.62 | 8.57 |
| area | 2.96 | 3.64 | 4.01 | 6.78 | 8.45 | 2.40 |
| centroid | 7.78 | 71.4 | 69.2 | 7.56 | 8.53 | 4.47 |
| convex hull | 145 | 408 | 415 | 948 | 182 | 154 |
| point in polygon | 75.3 | 265 | 267 | 132 | 98.0 | 53.9 |
| intersection | 2374 | 6223 | 6176 | — | — | — |
| buffer 0.1 | 11851 | 9886 | 9513 | — | — | — |

### 7.3 Ratios: Hare

Panel A compares the two GEOS bindings. A value of 1× means the same speed.
Panel B compares native Hare with native Rust. A value of 2× means that Hare takes twice the time.

![Panel A: hare-geos is between 0.96× and 1.10× of rust-geos. Panel B: hare-native is between 0.97× and 12.26× of rust-geo.](docs/img/ratios.svg)

### 7.4 Ratios: Mojo

Panel A compares `mojo-native` with Rust `geo`. Panel B compares `mojo-unchecked` with Rust `geo`. Panel C compares `mojo-native` with GEOS (`rust-geos`). A value below 1× means that Mojo is faster.

![Panel A: mojo-native is between 1.10× and 2.86× of rust-geo. Panel B: mojo-unchecked is between 0.58× and 1.29× of rust-geo. Panel C: mojo-native is between 0.12× and 2.32× of GEOS.](docs/img/mojo.svg)

## 8. Findings

All ratios in this section are for N = 100,000.

### 8.1 The Hare binding adds almost no cost

- `hare-geos` and `rust-geos` are within 4% of each other for 6 of 7 operations.
- The largest difference is for area: 10%. Area is the fastest GEOS call, approximately 36 ns. The extra cost is approximately 4 ns for each call.
- For heavy operations, the time is in GEOS. The calling language has no measurable effect.

### 8.2 Rust `geo` is faster than GEOS for most operations

- Intersection: `geo` is 2.6× faster.
- Convex hull: `geo` is 2.8× faster.
- WKB load: `geo` is 11× faster. GEOS makes a full geometry object for each polygon.
- Buffer: GEOS is 1.2× faster.
- Centroid through GEOS is 9× slower than a native loop. Each GEOS call makes a new point geometry, then the caller deletes it.

### 8.3 Native Hare is near Rust for simple loops

- Centroid: Hare is 0.97× the time of Rust.
- Point in polygon: Hare is 1.8× the time of Rust.
- Area: Hare is 2.3× the time of Rust.

These loops use only floating-point arithmetic on a slice. qbe makes direct code for them. LLVM does more optimization, for example loop unrolling and vector instructions.

### 8.4 Native Hare is slow for generic and byte-level code

- Convex hull: Hare is 6.5× the time of Rust. Hare's `sort::sort` calls the compare function through a pointer for each comparison. Rust inlines the compare function into the sort.
- WKB load: Hare is 12× the time of Rust. Hare reads each `f64` through calls to `endian::legetu64` and `math::f64frombits`. qbe does not inline these calls. Rust reads each `f64` with one load instruction.

### 8.5 A prepared geometry has a fixed cost

- At N = 100,000, each polygon has only 10 points.
- GEOS spends most of the point-in-polygon time to prepare each polygon.
- The GEOS time increases from 114 ms (N = 10,000) to 265 ms (N = 100,000), for the same 1,000,000 points.
- The simple crossing tests are faster in this case: Hare 132 ms, Mojo 98 ms, Mojo without bounds checks 54 ms.

### 8.6 Native Mojo is near Rust, and bounds checks are the main cost

`mojo-native` uses the default build. Bounds checks are on.

| Operation | mojo-native ÷ rust-geo | mojo-unchecked ÷ rust-geo | Cost of bounds checks |
|---|---:|---:|---:|
| load (WKB) | 1.29× | 1.29× | 1.0× |
| area | 2.86× | 0.81× | 3.5× |
| centroid | 1.10× | 0.58× | 1.9× |
| convex hull | 1.26× | 1.07× | 1.2× |
| point in polygon | 1.30× | 0.72× | 1.8× |

- With bounds checks, Mojo takes 1.1× to 1.3× the Rust time for four operations. Area takes 2.9×.
- The tight index loops (area, centroid, point in polygon) read `p[i]` to `p[i + 3]` in each step. The optimizer does not remove the checks in these loops.
- Without bounds checks, Mojo is faster than Rust for area, centroid and point in polygon. See "Why `mojo-unchecked` is faster than Rust" below.
- Rust `geo` is safe without this cost. Its loops use iterators, and the compiler removes the checks.
- Load does not change, because the WKB reader already uses `unsafe_` pointer reads after one length check (section 14.2).
- Convex hull is near Rust. The `Comparable` trait lets the sort inline the comparison. Hare's sort uses a function pointer and takes 6.5× the Rust time.

#### Why `mojo-unchecked` is faster than Rust

- **Not the CPU target.** A Rust build with `RUSTFLAGS="-C target-cpu=native"` runs at the same speed as the generic build: area 2.86 ms against 2.85 ms, point in polygon 71.3 ms against 70.9 ms.
- **The algorithms are different.** The `geo` area function shifts each coordinate by the first coordinate to decrease rounding errors. This adds two subtractions for each vertex. The Mojo and Hare area functions do not shift. The `geo` centroid and point-in-polygon functions also accept all geometry types and test boundary cases.
- Thus the `mojo-unchecked` lead measures less work for each vertex. It does not show that Mojo makes faster code than Rust.

#### Safe loop shapes do not remove the bounds checks

`mojo/variants.mojo` tests six forms of the area loop. All forms use the default build, with bounds checks on. Time for one area pass at N = 100,000 (best of 12):

| Loop form | Safe | Time (ms) |
|---|:-:|---:|
| `while i + 3 < len(p)` with `p[i]` (the port) | ✔ | 8.29 |
| `for i in range(0, n - 3, 2)` with the length in a variable | ✔ | 8.44 |
| `for v in p` (element iteration, no index) | ✔ | 10.13 |
| Index a `Span` of the list | ✔ | 8.40 |
| Unsigned (`UInt`) indices | ✔ | 8.08 |
| `p.unsafe_get(i)` | — | 2.35 |

- No safe form removes the cost of the bounds checks in Mojo 1.2.
- `unsafe_get` gives the same speed as `mojo-unchecked` (2.40 ms). The loop condition `i + 3 < len(p)` keeps each read in bounds. Thus `unsafe_get` in a small, checked loop is the practical method for hot loops.
- Rust gets this result in safe code. The `geo` loops use iterators, and the compiler removes the checks.

### 8.7 Native Mojo is faster than GEOS for simple operations

| Operation | mojo-native ÷ rust-geos |
|---|---:|
| load (WKB) | 0.12× |
| area | 2.32× |
| centroid | 0.12× |
| convex hull | 0.45× |
| point in polygon | 0.37× |

- Mojo is faster than GEOS for four of five operations, with bounds checks on.
- Area is the exception. The GEOS area call is a tight C++ loop with no checks. Without bounds checks, Mojo takes 0.66× the GEOS time.
- This comparison has a limit. GEOS does more work for each call: it makes geometry objects, checks for errors, and supports all geometry types.

### 8.8 Conclusion

- A Hare binding to GEOS is small (approximately 170 lines) and fast. Use it for geometry work in Hare.
- A larger native Hare port is not recommended. It is slower than GEOS and `geo`. It does not have their robust overlay, buffer and predicate algorithms.
- Native Mojo code is close to Rust `geo` with the default safety checks. Without bounds checks it is faster than Rust in tight loops, because its algorithms do less work for each vertex. The Mojo port has 108 lines of code without blank lines, in Python syntax.
- Mojo is the better native language for this work than Hare. The LLVM backend, inlined generics and `unsafe_` pointer reads remove the Hare slowdowns.
- For overlay and buffer, use GEOS or Rust `geo`. The experiment does not port these algorithms.
- For the best speed with full safety, use Rust `geo`.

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
- Python 3.10 or later, for the Mojo package.
- Mojo 1.2 or later.
- Approximately 3 GB of free disk space.

### 10.2 Install the packages (Arch Linux)

1. Install the packages:

   ```sh
   sudo pacman -S hare geos rust pkgconf
   ```

2. Make a Python virtual environment for Mojo:

   ```sh
   python3 -m venv ~/mojo-env
   ```

3. Install Mojo in the virtual environment:

   ```sh
   ~/mojo-env/bin/pip install mojo
   ```

4. Make sure that Mojo runs:

   ```sh
   ~/mojo-env/bin/mojo --version
   ```

`run.sh` uses `~/mojo-env/bin/mojo`. To use a different Mojo, set the `MOJO` environment variable.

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

4. Run the tests for the native Mojo port:

   ```sh
   ~/mojo-env/bin/mojo run -I mojo mojo/test_native.mojo
   ```

5. Make sure that the last line is `all native tests pass`.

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
| `mojo/native.mojo` | Native Mojo port: WKB read, area, centroid, convex hull, point in polygon. |
| `mojo/test_native.mojo` | Tests for the native Mojo port. |
| `mojo/bench.mojo` | Mojo benchmark program for `mojo-native` and `mojo-unchecked`. |
| `mojo/variants.mojo` | Six forms of the Mojo area loop, timed with bounds checks on. |
| `run.sh` | Builds, generates data, runs all implementations, compares checksums. |
| `results.csv` | Raw results from the run in section 7. |
| `docs/make_figures.py` | Draws the figures in `docs/img/`. |

## 12. Limits

- **Compiler difference.** Hare uses qbe. Rust uses LLVM. The Hare native comparison measures the compiler as much as the language. Mojo and Rust both use LLVM.
- **CPU target.** Mojo compiles for the host CPU by default. The Rust build uses the generic aarch64 target. A test with a Rust build for the host CPU showed no change in speed (section 8.6).
- **Mojo safety.** `mojo-unchecked` removes the bounds checks. It is not safe code. It shows the cost of the checks only.
- **Virtual machine.** OrbStack cannot pin a process to one CPU. The method uses medians to decrease the effect of noise.
- **Synthetic data.** Real data has holes, multipolygons and very different vertex counts. The results can be different for real data.
- **Not measured.** Spatial index joins (GEOS STRtree and `rstar`), multithreading and memory use.
- **Versions.** Hare is not at version 1.0. The language and standard library can change. Mojo 1.2 is new, and its standard library also changes. For example, Mojo 1.2 renamed the pointer operations to `unsafe_` names.

## 13. Language survey

This section records why Mojo is the second language in the experiment, and which languages are candidates for the next step. The survey was done in November 2026.

### 13.1 Selection criteria

A candidate language must have all of these properties:

1. The project is in active development.
2. The syntax is similar to Python or to C.
3. The compiler prevents memory errors, as Rust does.
4. The language is less complex than Rust.
5. The language can call a C library, for example `libgeos_c`.

### 13.2 What the Hare results changed

- **Binding.** The binding cost is approximately 0% in each language that can call C. A new GEOS binding measures GEOS again. It gives little new information.
- **Port.** A port that matches GEOS is not possible in a small project. GEOS has approximately 300,000 lines of C++.
- **Question.** The open question is the speed and the ease of native geometry code. Thus each new language gets a native port of the same five algorithms. GEOS stays as a reference column.

### 13.3 Candidates

| Language | Syntax | Status (Nov 2026) | Memory safety | Decision |
|---|---|---|---|---|
| Mojo | Python | 1.2.0, October 2026. The compiler is open source (Apache 2.0) since August 2026. | Ownership and lifetime checks at compile time. No garbage collector. | **Selected.** See section 14. |
| Inko | Own syntax, close to Ruby | 0.21.1, July 2026. Active. | Single ownership. No garbage collector. | **Next candidate.** The memory model is simpler than Rust. The language is designed for concurrent programs. |
| Swift 6 | C family | Mature. Active. Runs on Linux. | Safe by default. Strict memory-safety mode. Move-only (`~Copyable`) types. Uses reference counting (ARC). | Second choice. The GEOSwift binding exists. |
| Fil-C | C | 0.68x, July 2026. Active. | Run-time checks and a garbage collector. Unchanged C and C++ code becomes memory safe. | Possible later test: compile GEOS itself with Fil-C to measure the cost of safety. |
| V | Close to Go | 0.5.2, July 2026. Before 1.0. | Garbage collector by default. Autofree is "not production ready". | Rejected. It does not prevent memory errors at compile time. |
| Nim 2 / Nimony | Python | Active. Nim 3 has no release date. | ARC/ORC. The designers call Nimony "mostly memory safe". | Rejected for now. |
| Zig | C family | 0.16, April 2026. | Manual memory management. | Excluded by request. |
| Odin, C3, Hare | C family | Active. | Manual memory management. | Simple, but no compile-time memory safety. |
| Hylo, Vale, Austral | Own syntax | Research. Vale appears stalled. | Value semantics, generational references, linear types. | Rejected. Not ready. |
| TrapC | C | Not released. | Planned. | Rejected. Not available. |

### 13.4 Why Mojo first

- The syntax is Python.
- The compiler checks ownership. A value cannot be destroyed while a reference to it exists.
- There is no garbage collector.
- Mojo compiles through MLIR and LLVM. Rust also uses LLVM. Thus the native comparison measures the language more than the compiler backend. The Hare comparison measured qbe against LLVM.
- Mojo runs on Linux ARM64 and on macOS with Apple silicon.

The risks:

- One company controls Mojo.
- Outside contributions to the compiler start at the end of 2026.
- Lifetimes are not yet fully first-class.
- There is no Mojo geometry library.

### 13.5 Sources

- [Mojo is now open source](https://simonwillison.net/2026/Aug/18/mojo-is-now-open-source/)
- [Mojo ownership](https://docs.modular.com/mojo/manual/values/ownership)
- [Mojo system requirements](https://docs.modular.com/mojo/requirements)
- [Inko 0.19.1 release](https://inko-lang.org/news/inko-0-19-1-is-released) and [Inko source](https://codeberg.org/inko-lang/inko)
- [Swift 6](https://swift.org/blog/announcing-swift-6/) and [GEOSwift](https://github.com/GEOSwift/GEOSwift)
- [Fil-C](https://fil-c.org/)
- [V memory management](https://docs.vlang.io/memory-management.html)
- [Nimony design](https://nim-lang.org/araq/nimony.html)
- [Type systems for memory safety](https://borretti.me/article/type-systems-memory-safety)

## 14. How the Mojo port works

The Mojo port is in `mojo/`. It has the same five algorithms as `native/native.ha`, and the same checksums.

### 14.1 Data types

A polygon is a closed ring of interleaved x, y values. A point is a small struct:

```mojo
@fieldwise_init
struct Point(Comparable, Copyable, ImplicitlyCopyable, Movable):
    var x: Float64
    var y: Float64

    # Lexicographic order, for the convex hull sort.
    def __lt__(self, other: Self) -> Bool:
        return self.x < other.x or (self.x == other.x and self.y < other.y)

comptime Polygon = List[Float64]
```

`Point` implements the `Comparable` trait. The standard `sort` function uses `__lt__` directly. The compiler can inline the comparison, as in Rust.

### 14.2 Unsafe operations have a name

To read an `f64` from WKB bytes, the port uses a pointer. Each pointer operation has the prefix `unsafe_`:

```mojo
# The callers check the record length first, so each read is in bounds.
@always_inline
def getf64(b: Span[UInt8, _], i: Int) -> Float64:
    return b.unsafe_ptr().unsafe_offset(i).unsafe_bitcast[Float64]().unsafe_load[alignment=1]()
```

- `parse_polygon` checks the record length before the loop.
- After this check, each read is in bounds.
- Mojo 1.2 marks the older names (`+`, `bitcast`, `load`) as deprecated. It asks for the `unsafe_` names.

All other code is safe Mojo. Lists own their memory. The compiler frees each list at its last use.

### 14.3 Errors

- `parse_point` and `parse_polygon` are `raises` functions.
- A wrong byte order, geometry type, ring count or length raises an `Error`.
- `mojo/test_native.mojo` tests the known areas, centroids, hulls and point-in-polygon results. It also tests that bad WKB raises an error.

### 14.4 Benchmark program

`mojo/bench.mojo` uses the same method as the other programs (section 6):

- It reads the same data files.
- It does 2 warm-up passes and 10 timed passes.
- It prints the same CSV columns.
- The `load` operation passes its result to `benchmark.keep`. This stops the optimizer from removing the parse.

### 14.5 Two builds of the same code

`run.sh` builds `mojo/bench.mojo` two times:

```sh
mojo build -I mojo -o bench-mojo mojo/bench.mojo
mojo build -I mojo -D ASSERT=none -o bench-mojo-unchecked mojo/bench.mojo
```

- The first build keeps the default bounds checks. It prints the name `mojo-native`.
- The second build removes the bounds checks. It prints the name `mojo-unchecked`.
- The program selects the name at compile time with `is_defined["ASSERT"]()`.

## 15. License

This project uses the MIT License. See [`LICENSE`](LICENSE).
