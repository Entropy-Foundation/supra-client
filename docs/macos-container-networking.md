# macOS + containers: network troubleshooting

Fixes / documents [issue #37](https://github.com/Entropy-Foundation/supra-client/issues/37):
the Supra CLI/node fails in a container on macOS (Apple Silicon, Podman with
x86_64 emulation) with:

```text
Error: No such device or address (os error 6)
```

## What the error means

`os error 6` is `ENXIO` ("No such device or address"). The process tried to
use a network address or interface that does not exist inside the container's
network namespace. It is not an authentication, balance or Move-compilation
problem: compilation succeeds and the failure happens only when the process
first talks to the network (deploy / transaction submission / peer dialing).

## Scope: what this repository can and cannot fix

The failing command in issue #37 is `supra move publish`, which talks to
`https://rpc-testnet.supra.com`. **That Move CLI and its HTTP/RPC client do
not live in this repository**: this repo builds the Substrate node binary
(`supra`, subcommands `build-spec`, `check-block`, `decode-public-key`, … —
there is no `move` subcommand here, no `publish` code and no client for
`rpc-testnet.supra.com`). So the root cause inside the Move CLI's own network
stack cannot be fixed from this repo; it belongs to whichever repository
builds the `entropy/supra-cli` image.

What this repo *does* own — and what was fixed here — is the container
deployment path (Dockerfile, `docker.script.sh`,
`scripts/create-bootnode.sh`, `Docker.README.md`). It had two defects that
produce exactly this class of failure on macOS:

1. **The docs told macOS users to run with `--network host`.**
   On macOS, Docker Desktop and Podman run containers inside a Linux VM.
   `--network host` attaches the container to the *VM's* network, not to the
   Mac, and `-p` port mappings are ignored when it is used. The node's ports
   (30333 p2p, 9933 RPC, 9944 WS) are then not reachable as documented.
2. **The node bound RPC/WS to loopback only.** Without `--rpc-external` /
   `--ws-external`, the node listens on `127.0.0.1` inside the container, so
   even correctly published ports (`-p 9944:9944`) never reach it: port
   forwarding targets the container's external interface, not its loopback.
   `--network host` on Linux masked this bug, which is why it only bites on
   macOS. Both flags are now passed by `docker.script.sh` and
   `scripts/create-bootnode.sh` (see "What changed" below).

A third, environmental factor from the report: the x86_64 image running under
emulation (`--platform linux/amd64`) on Apple Silicon. Prefer a native
`linux/arm64` build when one is available.

## How to diagnose it

Run these from the Mac host, then from inside the container
(`docker exec -it <container> sh`):

```sh
# 1. Is the RPC port actually reachable from the host?
curl -s -X POST http://127.0.0.1:9933 \
  -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":1,"method":"system_health","params":[]}'

# 2. Inside the container: what interfaces/addresses exist?
ip addr
# The address you dial (bootnode multiaddr / RPC URL host) must appear here
# or be reachable through the container's default route. A Mac host IP will
# not appear here — dialing it fails with ENXIO.

# 3. Inside the container: does DNS resolve the testnet RPC host?
getent hosts rpc-testnet.supra.com
curl -s https://rpc-testnet.supra.com -o /dev/null -w '%{http_code}\n'

# 4. What did the node actually log at startup?
docker logs <container> 2>&1 | head -50
```

If step 1 fails but the container is running, the node is listening on
loopback only or the ports were not published (stale image without
`--rpc-external --ws-external`, or `--network host` used on macOS). If step
2 shows the dialed IP on no interface, that address is wrong for this
container. If step 3 fails, it is container DNS, not the CLI.

## Workarounds (if the Move CLI itself still fails)

These apply to the `supra move publish` flow from issue #37, which lives
outside this repo:

1. **Run the CLI natively on the Mac** (no container, no `--platform
   linux/amd64` emulation) for `supra move publish`, and use the container
   only for the node.
2. **Use a native `linux/arm64` image** instead of the x86_64 image under
   emulation on Apple Silicon.
3. **Do not put the Mac host's IP in any multiaddr/URL the containerised
   process dials.** Use the container's published port on `127.0.0.1` from
   the host, or the other container's container-IP / service name from
   inside the same container network.
4. **Verify the RPC endpoint first** (`curl https://rpc-testnet.supra.com`)
   from inside the container before retrying the publish, to separate a
   container-network problem from a CLI problem.
5. If the error persists with working container networking, the fault is in
   the Move CLI's network code (outside this repo) — capture
   `RUST_LOG=debug RUST_BACKTRACE=1` output and attach it to issue #37.

## What changed in this fix

- `docker.script.sh`: node started with `--rpc-external --ws-external`, so
  published ports (`-p 9933:9933 -p 9944:9944`) actually reach the RPC/WS
  servers from the host.
- `scripts/create-bootnode.sh`: same flags added to `NODE_COMMON_PARAMS`,
  covering all four node invocations in the local bootnode setup.
- `Dockerfile`: runtime image now also installs `iproute2`, `iputils-ping`
  and `dnsutils`, so `ip addr`, `ping` and `getent hosts` are available
  inside the container for the diagnosis steps above.
- `Docker.README.md`: macOS run commands no longer use `--network host`;
  Linux commands unchanged. Bootnode multiaddr guidance now warns against
  using the Mac host's IP.

Security note: `--rpc-external` together with the already-documented
`--rpc-methods Unsafe --rpc-cors all` exposes the Unsafe RPC surface on the
published ports. That was already the documented posture of this setup; this
change only makes the documented port mappings work. Do not publish these
ports on an untrusted network.

Note on file modes: depending on how this branch is checked out, the entry
scripts (`docker.script.sh`, `scripts/create-bootnode.sh`) may lose their
executable bit, which would break `ENTRYPOINT ["./start"]`. The Dockerfile
now runs `chmod +x` on them at build time, so the image is unaffected. If
you run the scripts directly from a checkout, run
`chmod +x docker.script.sh scripts/create-bootnode.sh` first.
