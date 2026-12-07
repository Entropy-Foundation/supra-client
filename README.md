# Supra

### Rust Setup

First, complete the [basic Rust setup instructions](./docs/rust-setup.md).

### Run

To build and launch, run bash script

```sh
./run-parts.sh
```

### Build

The `cargo run` command will perform an initial build. Use the following command to build the node
without launching it:

```sh
cargo build --release
```

#### Verified build (issues #35 and #36)

The toolchain is pinned by the `rust-toolchain` file: **Rust 1.54.0** (stable for
the node, plus a `nightly-2021-09-01` toolchain with the
`wasm32-unknown-unknown` target for the runtime Wasm build — see
[docs/rust-setup.md](./docs/rust-setup.md)).

Two build failures were fixed:

- **Native `cargo build` failed in `librocksdb-sys` (#35).** On a system with
  a modern `libclang`, `bindgen` 0.59.1 panicked with
  `"enum_(unnamed_at_...)" is not a valid Ident` while generating the RocksDB
  bindings. `librocksdb-sys 6.20.3` requires `bindgen ^0.59`, so the fix is a
  vendored `bindgen` 0.59.1 with a backport of the upstream 0.62.0 fix (see
  `vendor/bindgen/PATCH.md` and the `[patch.crates-io]` section in the
  workspace `Cargo.toml`). With the patch, the bindings generate correctly
  with modern `libclang`.
- **The `Dockerfile` build failed installing `cargo-chef` (#36).** The
  unpinned `cargo install cargo-chef` resolved to 0.1.71, which needs
  `clap ^4` and cannot even resolve under Rust 1.54. The `Dockerfile` now
  installs `cargo-chef 0.1.36 --locked`, the newest `cargo-chef` that
  installs under Rust 1.54 (0.1.54+ needs `clap` 4; 0.1.37–0.1.53 resolve
  to `clap` 3.2.x, which is edition 2021 and needs Rust >= 1.56).

System prerequisites (Ubuntu/Debian):

```sh
sudo apt install -y cmake pkg-config libssl-dev git build-essential clang libclang-dev curl
```

On a host with GCC 13+, the bundled RocksDB 6.20 C++ sources also need:

```sh
CXXFLAGS="-include cstdint" cargo build --release
```

(older GCC/libstdc++ provided the `<cstdint>` include transitively; GCC 13
does not, and `compaction_iteration_stats.h` fails with
`'uint64_t' does not name a type`. Do not set `CFLAGS` as well: it breaks
the `ring` crate, whose build script assembles `.S` files with the C
compiler driver.)

To build the Docker image:

```sh
docker build -t supra-client .
```

Note: the `Dockerfile` stages still run `rustup update nightly` to fetch the
latest nightly toolchain for the runtime Wasm build; that step was not
changed by this fix, and the Docker image itself could not be built here
(no Docker daemon in this environment). For a native build, the verified
nightly is `nightly-2021-09-01` (see `docs/rust-setup.md`); if the Docker
Wasm step fails with a newer nightly, pin that version in the `Dockerfile`
too.

### Launch

To launch alone when workspace has been built, run:

```sh
./target/release/supra --dev --tmp --enable-offchain-indexing true
```

### Embedded Docs

Once the project has been built, the following command can be used to explore all parameters and
subcommands:

```sh
./target/release/supra -h
```

## Run

The provided `cargo run` command will launch a temporary node and its state will be discarded after
you terminate the process. After the project has been built, there are other ways to launch the
node.

### Single-Node Development Chain

This command will start the single-node development chain with persistent state:

```bash
./target/release/supra --dev
```

Purge the development chain's state:

```bash
./target/release/supra purge-chain --dev
```

Start the development chain with detailed logging:

```bash
RUST_LOG=debug RUST_BACKTRACE=1 ./target/release/supra -lruntime=debug --dev
```

### Connect with Polkadot-JS Apps Front-end

Once the node template is running locally, you can connect it with **Polkadot-JS Apps** front-end
to interact with your chain. [Click here](https://polkadot.js.org/apps/#/explorer?rpc=ws://localhost:9944) connecting the Apps to your local node template.

Due to recent Substrate upgrade, paste the following custom types JSON in **Setting** > **Developer**

```json
{
  "AccountInfo": "AccountInfoWithDualRefCount"
}
```

## DHT Peer Behaviour



## Template Structure

A Substrate project such as this consists of a number of components that are spread across a few
directories.

### Node

A blockchain node is an application that allows users to participate in a blockchain network.
Substrate-based blockchain nodes expose a number of capabilities:

-   Networking: Substrate nodes use the [`libp2p`](https://libp2p.io/) networking stack to allow the
    nodes in the network to communicate with one another.
-   Consensus: Blockchains must have a way to come to
    [consensus](https://substrate.dev/docs/en/knowledgebase/advanced/consensus) on the state of the
    network. Substrate makes it possible to supply custom consensus engines and also ships with
    several consensus mechanisms that have been built on top of
    [Web3 Foundation research](https://research.web3.foundation/en/latest/polkadot/NPoS/index.html).
-   RPC Server: A remote procedure call (RPC) server is used to interact with Substrate nodes.

There are several files in the `node` directory - take special note of the following:

-   [`chain_spec.rs`](./node/src/chain_spec.rs): A
    [chain specification](https://substrate.dev/docs/en/knowledgebase/integrate/chain-spec) is a
    source code file that defines a Substrate chain's initial (genesis) state. Chain specifications
    are useful for development and testing, and critical when architecting the launch of a
    production chain. Take note of the `development_config` and `testnet_genesis` functions, which
    are used to define the genesis state for the local development chain configuration. These
    functions identify some
    [well-known accounts](https://substrate.dev/docs/en/knowledgebase/integrate/subkey#well-known-keys)
    and use them to configure the blockchain's initial state.
-   [`service.rs`](./node/src/service.rs): This file defines the node implementation. Take note of
    the libraries that this file imports and the names of the functions it invokes. In particular,
    there are references to consensus-related topics, such as the
    [longest chain rule](https://substrate.dev/docs/en/knowledgebase/advanced/consensus#longest-chain-rule),
    the [Aura](https://substrate.dev/docs/en/knowledgebase/advanced/consensus#aura) block authoring
    mechanism and the
    [GRANDPA](https://substrate.dev/docs/en/knowledgebase/advanced/consensus#grandpa) finality
    gadget.

After the node has been [built](#build), refer to the embedded documentation to learn more about the
capabilities and configuration parameters that it exposes:

```shell
./target/release/supra --help
```

### Runtime

In Substrate, the terms
"[runtime](https://substrate.dev/docs/en/knowledgebase/getting-started/glossary#runtime)" and
"[state transition function](https://substrate.dev/docs/en/knowledgebase/getting-started/glossary#stf-state-transition-function)"
are analogous - they refer to the core logic of the blockchain that is responsible for validating
blocks and executing the state changes they define. The Substrate project in this repository uses
the [FRAME](https://substrate.dev/docs/en/knowledgebase/runtime/frame) framework to construct a
blockchain runtime. FRAME allows runtime developers to declare domain-specific logic in modules
called "pallets". At the heart of FRAME is a helpful
[macro language](https://substrate.dev/docs/en/knowledgebase/runtime/macros) that makes it easy to
create pallets and flexibly compose them to create blockchains that can address
[a variety of needs](https://www.substrate.io/substrate-users/).

Review the [FRAME runtime implementation](./runtime/src/lib.rs) included in this template and note
the following:

-   This file configures several pallets to include in the runtime. Each pallet configuration is
    defined by a code block that begins with `impl $PALLET_NAME::Config for Runtime`.
-   The pallets are composed into a single runtime by way of the
    [`construct_runtime!`](https://crates.parity.io/frame_support/macro.construct_runtime.html)
    macro, which is part of the core
    [FRAME Support](https://substrate.dev/docs/en/knowledgebase/runtime/frame#support-library)
    library.

### Pallets

The runtime in this project is constructed using many FRAME pallets that ship with the
[core Substrate repository](https://github.com/paritytech/substrate/tree/master/frame) and a
template pallet that is [defined in the `pallets`](./pallets/template/src/lib.rs) directory.

A FRAME pallet is compromised of a number of blockchain primitives:

-   Storage: FRAME defines a rich set of powerful
    [storage abstractions](https://substrate.dev/docs/en/knowledgebase/runtime/storage) that makes
    it easy to use Substrate's efficient key-value database to manage the evolving state of a
    blockchain.
-   Dispatchables: FRAME pallets define special types of functions that can be invoked (dispatched)
    from outside of the runtime in order to update its state.
-   Events: Substrate uses [events](https://substrate.dev/docs/en/knowledgebase/runtime/events) to
    notify users of important changes in the runtime.
-   Errors: When a dispatchable fails, it returns an error.
-   Config: The `Config` configuration interface is used to define the types and parameters upon
    which a FRAME pallet depends.

### Using Nix

Install [nix](https://nixos.org/) and optionally [direnv](https://github.com/direnv/direnv) and [lorri](https://github.com/target/lorri) for a fully plug
and play experience for setting up the development environment. To get all the correct dependencies activate direnv `direnv allow` and lorri `lorri shell`.
