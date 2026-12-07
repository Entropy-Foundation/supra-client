# Patched vendored `bindgen` 0.59.1

This directory is a vendored copy of [`bindgen`
0.59.1](https://crates.io/crates/bindgen/0.59.1) (the upstream `README.md`
is kept as-is), used through the `[patch.crates-io]` section in the
workspace root `Cargo.toml`.

## Why is `bindgen` vendored and patched?

`librocksdb-sys 6.20.3` (pulled in by `sc-client-db` via `kvdb-rocksdb` /
`rocksdb 0.16.0`) requires `bindgen ^0.59`, so a plain `cargo update` cannot
move `bindgen` to a newer release.

`bindgen` 0.59.1 cannot generate the RocksDB bindings on a system with a
modern `libclang` (see
[supra-client#35](https://github.com/Entropy-Foundation/supra-client/issues/35)).
Newer `libclang` versions spell anonymous declarations as e.g.
`enum (unnamed at rocksdb/include/rocksdb/c.h:854:1)`, and `bindgen` 0.59
uses that spelling verbatim as the Rust item name. Generating the bindings
then panics in the `librocksdb-sys` build script:

```text
thread 'main' panicked at '.../proc-macro2-1.0.28/src/fallback.rs:702:9':
"enum_(unnamed_at_rocksdb/include/rocksdb/c_h_854_1)" is not a valid Ident
```

The anonymous `enum` is the block-based table index-type enum in
`rocksdb/include/rocksdb/c.h` (around line 854); its constants are used as
plain integers, so the type itself needs no Rust name.

## The patch

This is a backport of the fix upstream made in `bindgen` 0.62.0
(`bindgen` 0.62.0 is the earliest release that generates the RocksDB bindings
with a modern `libclang`; 0.61.0 still fails the same way). Two changes:

1. `src/clang.rs` — new `Cursor::is_anonymous()` wrapper around
   `clang_Cursor_isAnonymous` (a `libclang` API available since forever).
2. `src/ir/ty.rs` — in `Type::from_clang_ty`, an anonymous declaration gets
   an empty name instead of the `libclang` spelling, restoring the behaviour
   of older `libclang` versions. The existing unnamed-enum/struct handling in
   codegen then emits the constants without a type name.

No other file is modified. The vendored tree is the published `bindgen`
0.59.1 crate with `Cargo.lock`, `Cargo.toml.orig` and the `csmith-fuzzing`
harness removed.

## How it was verified

* A standalone `bindgen` run over `rocksdb/include/rocksdb/c.h` with
  `libclang` 18: unpatched 0.59.1 / 0.60.1 / 0.61.0 panic with the error above;
  the patched 0.59.1 succeeds (as do upstream 0.62.0 and 0.63.0+), and the
  generated bindings contain the three
  `rocksdb_block_based_table_index_type_*` constants.
* `cargo build -p librocksdb-sys` with this patch gets past the `bindgen`
  build script and compiles the bundled RocksDB C++ sources. (On a host with
  GCC 13+, the C++ compile itself needs `CXXFLAGS="-include cstdint"`; see
  `docs/rust-setup.md`.)
