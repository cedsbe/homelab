# Talos

Rendered with [topf](https://github.com/postfinance/topf) (pin the version, it is young).
Create `topf.yaml` following the topf documentation, pointing at:

- `schematic.yaml` (Image Factory schematic: `siderolabs/i915`, `siderolabs/intel-ucode`)
- `patches/all/` and `patches/control-plane/`

`task talos:iso` registers the schematic, writes its ID to `schematic.id` (commit it) and downloads the ISO to `out/`. Fallback if topf misbehaves: `talosctl gen config` plus these patches.

Before installing: update the M70q BIOS. Talos wipes the target disk.
