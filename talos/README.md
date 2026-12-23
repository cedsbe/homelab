# Talos

Rendered with [topf](https://github.com/postfinance/topf), pinned in `.mise.toml`.

| Path | Content |
|---|---|
| `topf.yaml` | Cluster and node definition |
| `schematic.yaml` | Image Factory schematic: `siderolabs/i915`, `siderolabs/intel-ucode` |
| `all/` | Patches for every node |
| `control-plane/` | Patches for control plane nodes |
| `secrets.sops.yaml` | Cluster secrets, created by topf on first use, encrypted. Commit it. |

Patches use the multi-document format of Talos 1.14. Do not mix in the old `machine:` or `cluster:` fields.

## ISO

`task talos:iso` registers the schematic, writes its ID to `schematic.id` (commit it) and downloads the ISO to `out/`.

To write it to a USB stick, find the stick (`diskutil list external physical` on macOS, `lsblk` on Linux), then:

```bash
task talos:usb DISK=/dev/diskN
```

**The stick is erased.** The task only accepts a whole external disk and asks for confirmation.

## Install

1. Boot the node from the ISO. It starts in maintenance mode and shows its IP address.

2. Find the install disk. It is the internal one, not the USB stick:

   ```bash
   talosctl get disks --insecure -n <node-ip>
   ```

3. In `topf.yaml`, set `installDisk`, the `network*` values and `clusterEndpoint` (the static address). Set `ip` to the DHCP address shown by the node.

4. Unplug the USB stick, then run `task talos:bootstrap`. **Talos takes over the install disk.** The task runs the two commands below and pauses between them. To do it by hand, from this folder:

   ```bash
   topf apply
   ```

   The node installs, reboots and comes up on its static address. Change `ip` in `topf.yaml` to that address, then bootstrap:

   ```bash
   topf apply --auto-bootstrap --allow-not-ready
   ```

   `--allow-not-ready` is needed because topf skips nodes that are not ready, and the node is not ready until etcd is bootstrapped.

5. Fetch the client configs (the kubeconfig is only valid for 12 hours):

   ```bash
   mkdir -p ../.talos ../.kube
   topf talosconfig > ../.talos/talosconfig
   topf kubeconfig > ../.kube/config
   ```

The node stays `NotReady` until Cilium is installed with `task bootstrap:cluster`. Until then, `topf apply` needs `--allow-not-ready` every time.

Fallback if topf misbehaves: `talosctl gen config` plus these patches.
