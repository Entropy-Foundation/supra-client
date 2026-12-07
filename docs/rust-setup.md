---
title: Installation
---

This page will guide you through the steps needed to prepare a computer for development with the
Substrate Node Template. Since Substrate is built with
[the Rust programming language](https://www.rust-lang.org/), the first thing you will need to do is
prepare the computer for Rust development - these steps will vary based on the computer's operating
system. Once Rust is configured, you will use its toolchains to interact with Rust projects; the
commands for Rust's toolchains will be the same for all supported, Unix-based operating systems.

## Unix-Based Operating Systems

Substrate development is easiest on Unix-based operating systems like macOS or Linux. The examples
in the Substrate [Tutorials](https://substrate.dev/tutorials) and [Recipes](https://substrate.dev/recipes/)
use Unix-style terminals to demonstrate how to interact with Substrate from the command line.

### macOS

Open the Terminal application and execute the following commands:

```bash
# Install Homebrew if necessary https://brew.sh/
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/master/install.sh)"

# Make sure Homebrew is up-to-date, install openssl and cmake
brew update
brew install openssl cmake
```

### Ubuntu/Debian

Use a terminal shell to execute the following commands:

```bash
sudo apt update
# May prompt for location information
sudo apt install -y cmake pkg-config libssl-dev git build-essential clang libclang-dev curl
```

### Arch Linux

Run these commands from a terminal:

```bash
pacman -Syu --needed --noconfirm cmake gcc openssl-1.0 pkgconf git clang
export OPENSSL_LIB_DIR="/usr/lib/openssl-1.0"
export OPENSSL_INCLUDE_DIR="/usr/include/openssl-1.0"
```

### Fedora/RHEL/CentOS

Use a terminal to run the following commands:

```bash
# Update
sudo dnf update
# Install packages
sudo dnf install cmake pkgconfig rocksdb rocksdb-devel llvm git libcurl libcurl-devel curl-devel clang
```

## Rust Developer Environment

This project uses [`rustup`](https://rustup.rs/) to help manage the Rust toolchain. First install
and configure `rustup`:

```bash
# Install
curl https://sh.rustup.rs -sSf | sh
# Configure
source ~/.cargo/env
```

The toolchain is pinned by the `rust-toolchain` file in the repository root:
**Rust 1.54.0**. `rustup` picks it up automatically inside the repository, so
there is no need to change the default toolchain. Install it explicitly with:

```bash
rustup toolchain install 1.54.0
```

The runtime is compiled to WebAssembly, which needs a nightly toolchain.
Use a nightly from the same era as this codebase — the latest nightly cannot
build the 2021 runtime code:

```bash
rustup toolchain install nightly-2021-09-01
rustup target add wasm32-unknown-unknown --toolchain nightly-2021-09-01
```

`substrate-wasm-builder` picks that toolchain up automatically; to be
explicit, export it when building:

```bash
WASM_BUILD_TOOLCHAIN=nightly-2021-09-01 cargo build --release
```

> Do **not** replace the pinned toolchain with a newer stable release just to
> build: `cargo build` failed on both Rust 1.54.0 and Rust 1.85.1 with the
> same `librocksdb-sys` error (issue #35), because the failure comes from
> `bindgen` 0.59.1 combined with a modern `libclang`, not from the Rust
> version. That failure is fixed by the vendored, patched `bindgen` (see
> `vendor/bindgen/PATCH.md`); keep the pinned 1.54.0 toolchain.

System libraries needed for the build (Ubuntu/Debian):

```bash
sudo apt update
sudo apt install -y cmake pkg-config libssl-dev git build-essential clang libclang-dev curl
```

`clang` / `libclang-dev` are required: `librocksdb-sys` generates its FFI
bindings with `bindgen` at build time.

On a host with GCC 13 or newer, the bundled RocksDB 6.20 C++ sources need one
extra flag (older `libstdc++` provided `<cstdint>` transitively; GCC 13 does
not):

```bash
CXXFLAGS="-include cstdint" cargo build --release
```

Do not set `CFLAGS` as well: it breaks the `ring` crate, whose build script
assembles `.S` files with the C compiler driver.

The Docker build (`Dockerfile`) uses `rust:1.54.0-slim-buster` and installs a
pinned `cargo-chef 0.1.36 --locked`; see the `Dockerfile` comments for why
that exact version is required (issue #36).
