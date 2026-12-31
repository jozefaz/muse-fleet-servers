# muse-netboot — the fleet's install service

muse-netboot is a purpose-built container. It is the only DHCP, TFTP,
and HTTP authority on the server VLAN. It records each new machine in
an inventory. It installs Debian on registered machines without
operator input. It boots installed machines from their local disks.
The complete source is in [`../container/`](../container/).

## Why not the stock netboot image

The project does not use the stock netboot.xyz container. A check of
the live system gave three findings:

1. The inventory listener operated as a side process that an operator
   started with `docker exec`. The listener was not a service. The
   listener stopped each time an operator recreated the container,
   and no message showed the failure.
2. All important provisioning state was in **one template environment
   string**. The state included the DHCP authority, the per-MAC pins,
   and the bootfile tags. Operators changed the string by token
   difference only. A configuration string in a user interface
   template is not a safe place for change control.
3. The stock image includes PXE service functions by design. A stock
   update or a new template can add the functions again, and no
   message shows the change. See the rule below. The rule shows why
   this risk is not acceptable.

## Design

The design uses one image (`debian:13`) and three supervised
services. The configuration is in **files in the repository**. The
configuration is never in template strings:

- **dnsmasq** — dnsmasq gives DHCP and TFTP (`tftp-secure`). The DHCP
  service is authoritative for the server segment only. DNS is
  disabled (`port=0`).
- **nginx** — nginx serves the boot tree and the payload tree over
  HTTP.
- **inventory listener** — a small Node service. The install
  environment and the inventory environment POST their reports to
  the listener. The listener writes each report to a file in the
  served tree. Each file name gives the source and the time. The
  operator tools read the files from the tree.

The entrypoint is a supervisor. The supervisor stops the container
when a check fails, and the failure gives a message. Before the
entrypoint starts a service, it makes sure that these conditions are
true. **If a service exits, the container exits.** A boot service
that operates in part is worse than a boot service that is fully
stopped:

1. The dnsmasq configuration file exists. The file passes
   `dnsmasq --test`.
2. **The configuration contains no `pxe-service` token.** A grep gate
   does this check.
3. The service identity owns every file under the TFTP root.
   `tftp-secure` refuses all other files. The entrypoint does this
   check at each start and repairs the ownership. Thus, a bad
   installation cannot break TFTP without a message.
4. The service user can read the dispatcher script and the fleet
   bootfile.

## The rule: no PXE-service lines, ever

Tests at the packet level on this Lenovo UNDI firmware show the
rule. **A `pxe-service` line in the dnsmasq configuration puts the
boot service into PXE mode. The line adds option 43 to the offers of
the service. With a `pxe-service` line, the firmware stops after the
DHCP ACK. The firmware does not fetch the bootfile.**

Plain DHCP boots the same firmware immediately. Plain DHCP gives the
server address and the bootfile name in option 67. Plain DHCP does
not use option 43.

The container applies this rule at start. This application is
condition 2 in the list above. An accident, an image update, or a
new template cannot break the rule. The staging probe (`probe.py`)
does the same check from the wire. The probe sends DISCOVER messages
with selected MAC addresses and PXE architectures. The probe fails
with a clear message if an offer contains option 43.

## The per-MAC registry

The registry identifies each known machine by MAC address. Each
machine has one state:

- `inventory` — Boot the inventory environment. The environment
  reports the hardware of the machine to the listener.
- `install` — Boot the installer for this machine. The installer does
  not need operator input.
- `installed-local` — Boot from the local disk (`sanboot`) only.

An unknown MAC address gets local boot only. The service cannot
damage a machine that the service does not know. A known machine
gets a DHCP pin. The pin gives the address and the fleet bootfile.
Other PXE clients get a generic bootfile for their architecture.

Two rules apply to the registry:

- **The first-boot phone-home of the installer is a log beacon.**
  The beacon has one purpose: it puts a line in a log. The beacon
  does not fetch a file. An HTTP result of 404 *is* the success
  signature. Judge the beacon by the log line, not by the status
  code.
- **Read the registry state back before any reboot.** A machine
  with the state `install` in the registry will install again at
  the next network boot. Read the state back before a reboot, a
  boot-order change, or an installer-adjacent step on a fleet
  machine. Make sure that the state is correct. See
  [operating-principles.md](operating-principles.md).

## Testing

`staging-test.sh` builds the image. The script tests the image on
an **isolated** Docker network with the same subnet shape. The
tests include DHCP probes for known and unknown MAC addresses. The
probes use BIOS, EFI, and plain-client shapes. The tests also
include TFTP byte comparisons of the bootfiles, HTTP fetches of the
installer tree, and a POST round trip to the listener.

Never operate two DHCP authorities on the real segment. Do staging
on the isolated network only.
