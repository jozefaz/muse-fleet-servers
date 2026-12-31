# Hardware

Four identical nodes:

- **Lenovo ThinkAgile HX1321** (ThinkSystem SR630-class, machine type 7Y89), 1U
- Xeon Silver 4208 — 8 cores / 16 threads
- 64 GB DDR4-2400
- Boot device: hardware RAID1 of 2× 128 GB M.2 SATA (~119 GiB) — OS only
- Data: 2× 480 GB Intel DC-series SATA SSDs per node — now raw Ceph OSDs
  (see [ceph.md](ceph.md))
- Network: 2× 10G ports in an LACP bond (data), 1× 1G XCC BMC port
- Firmware baseline: UEFI 4.30, XCC 10.40

**Version numbers are not applicability.** A newer UEFI (4.40) exists in
the vendor catalog but its release covers different machine types
(SR630/SR650) — it does not apply to the 7Y89. Check the applicability
list before treating any firmware as an upgrade.

## The locked power-profile standard

Identical on all four nodes, verified by full-pattern diff against a
reference node:

- Operating mode: **Custom Mode** — see the warning below
- `PlatformControlledType = Efficiency_FavorPower`
- `EnergyEfficientTurbo = Enable`, `TurboMode = Enable`,
  `CPUPstateControl = None`
- OS: CPU governor `schedutil`; PCIe ASPM `powersave`, which on this
  firmware requires the GRUB flags `pcie_aspm=force` (the FADT declares
  no ASPM support, so the kernel disables it unless forced)

Measured: ~53 W idle per node; an all-core burn holds full turbo at
~110 W with cores ≤ 53 °C — the FavorPower profile costs nothing
measurable under load. The fan floor (~5,300–5,900 RPM) is a platform
floor: the efficiency presets are indistinguishable at idle, and no
preset makes the chassis quieter.

> **Warning — the Custom Mode trap.** On this firmware, the entire
> `Processors_*` BIOS attribute group is **write-locked under any preset
> operating mode**. Values staged through Redfish `Bios/Pending` are
> accepted, reported as pending — and silently discarded at POST. The
> vendor's own config tool names the rule: the settings are read-only
> unless `OperatingModes.ChooseOperatingMode == Custom Mode`. If your
> BIOS settings "won't stick" on this platform, this is why. Set Custom
> Mode first, then set the group, then read back the *live* attributes
> after reboot — never trust the pending set.

## Boot order

**Network first, local disk second**, on every node. The firmware has
no PXE retry loop: a failed network boot parks at the UEFI "try to
boot" screen, and recovery is a BMC power cycle. On this firmware the
boot order lives in the UEFI NVRAM variable (set/read with
`efibootmgr` from the OS, or the vendor OEM Redfish BootSettings
resource) — the standard Redfish `Boot` object exposes no order array.
Note that an OS reinstall rewrites the order (the installer puts its
own entry first), so re-apply and re-verify after any install.

## Switch port pattern

- BMC ports: plain access ports on the management VLAN, portfast.
- Server data ports: **trunks** — native VLAN = the server VLAN, an
  explicit allowed list (that one VLAN; never `allowed vlan all`) —
  configured on the member ports *before* channelizing.
- Bundles carry the "do not suspend individual ports" setting (IOS XE:
  `no port-channel standalone-disable`), so a single leg forwards
  standalone during firmware PXE, before the OS bond exists to speak
  LACP. Without it, a PXE ROM that can't negotiate LACP gets nothing.
