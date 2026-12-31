# muse-netboot — the fleet's install service

A purpose-built container that is the only DHCP/TFTP/HTTP authority on
the server VLAN: it inventories new machines, installs Debian
unattended on registered ones, and boots installed ones from their
local disks. Complete source is in [`../container/`](../container/).

## Why not the stock netboot image

The stock netboot.xyz container was replaced after three findings,
each verified against the live system:

1. Its inventory listener ran as a `docker exec`'d side process — not
   a service. It died on every container recreate, invisibly.
2. All provisioning state that matters (DHCP authority, per-MAC pins,
   bootfile tags) lived in **one template environment string**, edited
   by token-diff. Configuration as a string in a UI template is where
   careful change control goes to die.
3. The stock image carries PXE-service machinery by design — and a
   stock update or template regeneration could reintroduce it
   silently. See the rule below for why that is disqualifying.

## Design

One image (`debian:13`), three supervised services, config as **files
in the repo** — never template strings:

- **dnsmasq** — DHCP (authoritative for the server segment only) +
  TFTP (`tftp-secure`). DNS is disabled (`port=0`).
- **nginx** — serves the boot/payload tree over HTTP.
- **inventory listener** — a small Node service; install and inventory
  environments POST their reports to it, and each POST lands as a
  timestamped per-source file in the served tree, where the operator
  tooling reads it.

The entrypoint is a fail-loud supervisor. Before starting anything it
enforces the invariants, and **if any service exits, the container
exits** — a half-up boot service is worse than a visibly down one:

1. The dnsmasq config exists and passes `dnsmasq --test`.
2. **No `pxe-service` token anywhere in the config** (grep gate).
3. Every file under the TFTP root is owned by the service identity —
   `tftp-secure` refuses anything else. Asserted and repaired at
   every start, so a bad deploy can never silently break TFTP.
4. The dispatcher script and the fleet bootfile are readable by the
   service user.

## The rule: no PXE-service lines, ever

Proven at packet level on these Lenovo UNDI firmwares: **any
`pxe-service` line in dnsmasq's config — which puts the boot service
into PXE mode and adds option 43 to its offers — makes the firmware
park after the DHCP ACK and never fetch its bootfile.** Pure plain
DHCP (server address + option 67 bootfile name, no option 43) boots
the same firmware instantly.

The container enforces this at startup (invariant 2) so the rule
cannot be violated by accident, an image update, or a regenerated
template. The staging probe (`probe.py`) asserts the same thing from
the wire: it sends DISCOVERs with chosen MACs and PXE architectures
and fails loudly if any offer carries option 43.

## The per-MAC registry

Every known machine is identified by MAC address and carries a state:

- `inventory` — boot the inventory environment; it reports the
  machine's hardware back to the listener.
- `install` — boot the unattended installer for this machine.
- `installed-local` — boot from the local disk (`sanboot`) and nothing
  else.

Unknown MACs get local-boot only: the service can do nothing harmful
to a machine it doesn't know. Known machines get DHCP pins (address +
the fleet bootfile); other PXE clients get generic bootfiles by
architecture.

Two disciplines around the registry:

- **The installer's first-boot phone-home is a log beacon.** Its HTTP
  fetch returning 404 *is* the success signature — the beacon exists
  to land in a log, not to fetch a file. Judge it by whether the log
  line arrived, not by the status code.
- **Verify the state by read-back before any reboot.** A machine whose
  registry still says `install` will reinstall itself the next time it
  network-boots. Before any reboot, boot-order change, or other
  installer-adjacent step on a fleet machine, read the registry state
  back and confirm it says what you think it says. See
  [operating-principles.md](operating-principles.md).

## Testing

`staging-test.sh` builds the image and exercises it on an **isolated**
docker network with the same subnet shape: DHCP probes for known and
unknown MACs across BIOS/EFI/plain-client shapes, TFTP byte-compares
of the bootfiles, HTTP fetches of the installer tree, and a listener
POST round-trip. Never run two DHCP authorities on the real segment —
staging happens on the isolated network or not at all.
