# Reference: https://github.com/LukeMathWalker/cargo-chef#without-the-pre-built-image

# Planner-stage:
# Generates `recipe.json` using `cargo chef`
FROM rust:1.54.0-slim-buster AS planner
WORKDIR /app
# NOTE: `cargo-chef` must be pinned. The unpinned install used to resolve to
# cargo-chef 0.1.71, which needs `clap ^4` and fails on Rust 1.54
# (supra-client#36: `failed to select a version for the requirement
# `clap = "^4"``). 0.1.36 is the newest cargo-chef that installs under
# Rust 1.54: 0.1.54+ needs clap 4, and 0.1.37-0.1.53 resolve to clap 3.2.x,
# which is edition 2021 (Rust >= 1.56). `--locked` pins the exact
# dependencies from cargo-chef 0.1.36's own Cargo.lock, so the install does
# not re-resolve to newer, incompatible crates.
RUN cargo install cargo-chef --version 0.1.36 --locked
COPY . .
RUN cargo chef prepare --recipe-path recipe.json \
    && rm -rf /tmp && rm -rf /root/.cargo/registry \
    && rm -rf /usr/local/rustup \
    && rm -rf target

# Cacher-stage:
# Caches all rust cargo dependencies
# Since dependencies do not change often, docker build does not need to download them everytime
FROM rust:1.54.0-slim-buster AS cacher
WORKDIR /app
RUN apt-get update -qq \
    && apt-get install -y -qq cmake libssl-dev clang libclang-dev \
    && rustup update stable && rustup update nightly \
    && rustup target add wasm32-unknown-unknown --toolchain nightly \
    && apt-get clean && rm -rf /var/lib/apt/lists/*
COPY --from=planner /usr/local/cargo/bin/cargo-chef /usr/local/cargo/bin/
COPY --from=planner /app/recipe.json .
RUN cargo chef cook --release --recipe-path recipe.json \
    && rm -rf /tmp && rm -rf /root/.cargo/registry \
    && rm -rf /usr/local/rustup

# Builder-Stage:
# Uses dependencies cached from the earlier stage to build the project
FROM rust:1.54.0-slim-buster AS builder
WORKDIR /app
RUN apt-get update -qq \
    && apt-get install -y -qq cmake libssl-dev clang libclang-dev \
    && rustup update stable && rustup update nightly \
    && rustup target add wasm32-unknown-unknown --toolchain nightly \
    && cargo install --force --git https://github.com/paritytech/substrate subkey \
    && apt-get clean && rm -rf /var/lib/apt/lists/*
COPY --from=cacher $CARGO_HOME $CARGO_HOME
COPY --from=cacher /app/target target
COPY --from=planner /app .
RUN cargo build --release \
    && mv target/release/supra /usr/local/bin/ \
    && mv /usr/local/cargo/bin/sub* /usr/local/bin/ \
    && rm -rf /tmp && rm -rf /root/.cargo/registry \
    && rm -rf /usr/local/rustup \
    && rm -rf $CARGO_HOME && rm -rf target

# Runtime-Stage:
# Contains the final binary and scripts
FROM debian:buster-slim AS runtime
COPY --from=builder /usr/local/bin/supra /usr/local/bin/
COPY --from=builder /usr/local/bin/sub* /usr/local/bin/
WORKDIR /app
COPY --from=planner /app/scripts/create-bootnode.sh scripts/
COPY --from=builder /app/docker.script.sh start
RUN apt-get update && apt-get install -y curl procps
EXPOSE 30333 9933 9944
ENTRYPOINT ["./start"]
