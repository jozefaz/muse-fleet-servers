# Hardware

Four identical nodes:

- **Lenovo ThinkAgile HX1321** (ThinkSystem SR630-class, machine type 7Y89), 1U
- Xeon Silver 4208 — 8 cores / 16 threads
- 64 GB DDR4-2400
- Boot device: hardware RAID1 of 2× 128 GB M.2 SATA (~119 GiB) — OS only
- Data: 2× 480 GB Intel DC-series SATA SSDs per node, now raw Ceph OSDs
  (see [ceph.md](ceph.md))
- Network: 2× 10G ports in an LACP bond (data), 1× 1G XCC BMC port
- Firmware baseline: UEFI 4.30, XCC 10.40

**Version numbers are not applicability.** A newer UEFI (4.40) exists
in the vendor catalog. Its release covers different machine types
(SR630/SR650). It does not apply to the 7Y89. Examine the applicability
list before you upgrade the firmware.

## The locked power-profile standard

The standard is identical on all four nodes. The author compared each
node with a reference node in a full-pattern diff:

- Operating mode: **Custom Mode** — see the caution below
- `PlatformControlledType = Efficiency_FavorPower`
- `EnergyEfficientTurbo = Enable`, `TurboMode = Enable`,
  `CPUPstateControl = None`
- OS: CPU governor `schedutil`. PCIe ASPM `powersave`. On this
  firmware, ASPM requires the GRUB flag `pcie_aspm=force`. The FADT
  declares no ASPM support, so the kernel disables ASPM unless the
  flag forces it.

The measurements show ~53 W at idle for each node. An all-core burn
holds full turbo at ~110 W with cores at ≤ 53 °C. Under load, the
FavorPower profile has no measurable cost. The fan floor
(~5,300–5,900 RPM) is a platform floor. The efficiency presets are
indistinguishable at idle, and no preset makes the chassis quieter.

> **CAUTION — the Custom Mode trap.** On this firmware, the full
> `Processors_*` BIOS attribute group is write-locked in all preset
> operating modes. The firmware accepts values that an operator stages
> through Redfish `Bios/Pending`. The firmware reports the values as
> pending. The firmware then discards the values silently at POST.
>
> The vendor config tool states the rule: the settings are read-only
> unless `OperatingModes.ChooseOperatingMode == Custom Mode`. If your
> BIOS settings do not stay set on this platform, the Custom Mode trap
> is the cause. Set Custom Mode first. Then set the group. Then read
> back the live attributes after the reboot. Do not trust the pending
> set.

## Boot order

The boot order is **network first and local disk second** on every
node. The firmware has no PXE retry loop. A failed network boot stops
at the UEFI "try to boot" screen. Recovery is a BMC power cycle.

On this firmware, the boot order is in the UEFI NVRAM variable. The
operator sets and reads the variable with `efibootmgr` from the OS.
The operator can also use the vendor OEM Redfish BootSettings
resource. The standard Redfish `Boot` object has no order array.

An OS reinstall rewrites the order. The installer puts its own entry
first. After any install, apply the order again and read the order
back.

## Switch port pattern

- BMC ports: plain access ports on the management VLAN, portfast.
- Server data ports: **trunks**. The native VLAN is the server VLAN.
  The allowed list is explicit and has that one VLAN only. Do not use
  `allowed vlan all`. Set the trunk configuration on the member ports
  first. Channelize the ports after that step.
- The bundles have the "do not suspend individual ports" setting
  (IOS XE: `no port-channel standalone-disable`). Thus, a single leg
  forwards traffic on its own during firmware PXE. At that time, the
  OS bond does not exist and cannot negotiate LACP. Without the
  setting, a PXE ROM that cannot negotiate LACP gets no traffic.
