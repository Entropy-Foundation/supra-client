# Supra

The Image exposes 3 ports `30333` `9933` `9944` which would need to be mapped to host ports appropriately.

> **macOS (Docker Desktop / Podman): do NOT use `--network host`.**
> On macOS containers run inside a Linux VM, so `--network host` attaches the
> container to the VM's network, not to your Mac, and `-p` port mappings are
> ignored when it is used. The result is that the node's RPC (9933), WS (9944)
> and p2p (30333) ports are not reachable from the host as documented, and any
> address taken from the Mac host (for example a `--bootnodes` multiaddr using
> the Mac's IP) does not exist inside the container — the OS reports it as
> `No such device or address (os error 6)`.
> On macOS run without `--network host` and publish the ports explicitly
> (see below). This works because the container entrypoint binds RPC/WS on
> all interfaces (`--rpc-external --ws-external`). On Apple Silicon, prefer a
> native `linux/arm64` image when available instead of running the x86_64
> image under emulation (`--platform linux/amd64`), which is known to break
> container networking. See
> [docs/macos-container-networking.md](./docs/macos-container-networking.md)
> for diagnosis steps (issue #37).

## Start bootnode

On Linux:

```bash
docker run --network host -it -v /home/$USER/data:/app/data -p 30333:30333 -p 9944:9944 -p 9933:9933 supraoracles/dhtimg1 --start-bootnode
```

On macOS (Docker Desktop / Podman) — no `--network host`, publish the ports:

```bash
docker run -it -v /home/$USER/data:/app/data -p 30333:30333 -p 9944:9944 -p 9933:9933 supraoracles/dhtimg1 --start-bootnode
```

### Important Files generated

- This will store 4 files inside the host computer's `/home/$USER/data` directory. We need the following 2 for adding more authority nodes to the network
  - `bootnode_decoded.key` - Stores peerid of the bootnode
  - `rawChainSpec.json` - Configuration file required by every node on the network

- Copy `rawChainSpec.json` manually to **all** hosts where a node is to be run

### Configure Peerid format

- This is a one time task that needs to be performed after you see blocks being finalized on bootnode
- [https://polkadot.js.org/apps/?rpc=wss%3A%2F%2Fdhtpoc.pocsupraoracles.com%3A443#/settings/developer](https://polkadot.js.org/apps/?rpc=wss%3A%2F%2Fdhtpoc.pocsupraoracles.com%3A443#/settings/developer)

- Paste the following value in the text box and click submit

    ```json
    {
      "PeerId": "(Vec<u8>)"
    }
    ```

## Add another authority node to the network

On Linux:

```bash
docker run --network host -it -v /home/$USER/data:/app/data -p 30333:30333 -p 9944:9944 -p 9933:9933 supraoracles/dhtimg1 \
       --bootnode /ip4/158.177.11.94/tcp/30333/p2p/<peer-id> \
       --chain-spec /app/data/rawChainSpec.json
```

On macOS (Docker Desktop / Podman) — no `--network host`, publish the ports:

```bash
docker run -it -v /home/$USER/data:/app/data -p 30333:30333 -p 9944:9944 -p 9933:9933 supraoracles/dhtimg1 \
       --bootnode /ip4/158.177.11.94/tcp/30333/p2p/<peer-id> \
       --chain-spec /app/data/rawChainSpec.json
```

  - The `--bootnodes` multiaddr must use an IP that is reachable **from inside
    the container**. Do not put the Mac host's IP there: that address does not
    exist on any interface inside the container, so connecting to it fails
    with `No such device or address (os error 6)`. Use the bootnode's
    published/container address instead (see
    [docs/macos-container-networking.md](./docs/macos-container-networking.md)).

  - Copy Peerid from Bootnode's `bootnode_decoded.key` file and replace it in the above command in place of `<peer-id>`

### Add node's Peerid to bootnode's keystore

- Place Bootnode's `rawChainSpec.json` file at `/home/$USER/data`
- Above command would place 1 file `auth_node.key` inside `/home/$USER/data` (i.e., the same directory where we placed `rawChainSpec.json` file)
- Last 2 lines of the file would look like the following:

  ```text
  owner: AccountId: 0xb60239b9b992599466d7d993c67912d42760f3a8257b45e756cd00dddb25db75
  node: PeerId: 0x002408011220ecf0f7fb9f5d1bffe6521bbe286c4def63e4b62884d00c0fea3999c2a44c4f3e
  ```

- On your local browser open [https://polkadot.js.org/apps/?rpc=wss%3A%2F%2Fdhtpoc.pocsupraoracles.com%3A443#/sudo](https://polkadot.js.org/apps/?rpc=wss%3A%2F%2Fdhtpoc.pocsupraoracles.com%3A443#/sudo)
    - Select `supraAuthorization` and `addWellKnownNode(node, owner)` from the 2 dropdowns
    - Paste `node: PeerId:`& `owner: AccountId:` values
    - "Submit" > "Sign and Submit"
- After the transaction gets written to the block you should see new blocks being _finalized_

