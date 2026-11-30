# geobench todo

- [x] Install geos, rust, pkgconf on arch
- [x] Rust: data generator + bench (geo, geos)
- [x] Hare: GEOS binding (geos/) + hare-geos path
- [x] Hare: native port (native/) with @test
- [x] run.sh with checksum comparison
- [x] Run N=10k and N=100k, 3 rounds; README results; commit

# Mojo (mojo-native)

- [x] Install Mojo 1.2.0 on arch (PyPI `mojo` in ~/mojo-env)
- [x] Port the 5 native ops to mojo/native.mojo, tests in mojo/test_native.mojo
- [x] mojo/bench.mojo, same CSV and checksums; add to run.sh
- [x] Full run (3 rounds, N=10k and 100k), plus mojo-unchecked build
- [x] README: language survey, Mojo results and findings; figures
- [x] Commit

# Mojo SIMD (mojo-simd)

- [x] area_simd, contains_simd in mojo/native.mojo; tests vs scalar
- [x] W sweep (2, 4, 8, 16); W=8 area, W=4 pip
- [x] bench rows, full run, README, figures

# Inko (inko-native)

- [x] Build Inko 0.21.1 with LLVM 21 (no llvm18 on Arch ARM)
- [x] inko/src/native.inko, inko/test/test_native.inko (5 tests pass)
- [x] inko/src/bench.inko; add to run.sh
- [x] Full run (8 implementations), README, docs/index.html, figures
