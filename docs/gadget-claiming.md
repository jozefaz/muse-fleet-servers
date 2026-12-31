# Claiming the servers into Muse as gadgets

Each fleet server also operates the **Muse Gadget** service. The
operator claimed each server into Muse as a paired device. This
document is the playbook for that claim. The document also explains
what a claim gives to Muse.

## What a claimed gadget gives Muse

A paired gadget gives Muse a **LAN-local vantage on that host**.
Muse can operate commands on the machine through the gadget
service. Muse can also work with files on the machine. The service
makes the connection itself and keeps the connection registered.
The vantage does not depend on the remote-access path that you
normally use for the LAN.

SSH relays, VPNs, and tunnels can all be down. The gadget on a
server stays reachable from inside the network. This independence
is the reason for the early claim of the fleet servers. A node that
is a gadget is a beachhead for access to all other devices on its
segment.

The vantage has a hard limit. **A gadget sees the network from the
seat of its own host, under the firewall rules of that segment.**
A server on the server VLAN can have no route to the management
LAN. The firewall policy of the segment decides the route. Such a
server cannot reach the BMCs through its gadget. The health of the
pairing does not change this fact. A claim gives you the host. A
claim also gives you exactly the network view that the host already
has.

## The two patterns used here

**Bare-host service (the fleet servers).** The operator installs
the gadget SDK directly on the OS of the server, as a systemd
service. The service operates under a dedicated non-root account.
The state of the service is in `/var/lib/musegadget`. The state
includes the device identity, the pairing, and the SDK token. Only
root can read the token (`0600`).

**SDK-only container (the Docker host elsewhere in the lab).** The
same service operates alone in a container. The container uses
Debian and systemd as PID 1. The only job of the container is to be
a gadget. The SDK installation and the state directory are bind
mounts from the persistent storage of the host. Thus, the device
identity and the pairing live in the bind mounts, not in the
container.

Recreate the container, and the gadget returns with the same
identity. The container publishes no inbound ports. The service
makes the outbound connection itself.

Two notes apply to the container pattern:

- The installer stops cleanly at a token and pairing gate when you
  operate it with `--no-pair`. Thus, the installation and the claim
  can be two separate steps.
- BLE pairing needs a Bluetooth adapter that the container can see.
  A host with no adapter stops at that gate. The gate opens after
  you pass an adapter through to the container.

## The claim, step by step

Do the claim for **one host at a time**, in this order:

1. **Install and stop at the gate.** Install the SDK. Enable the
   service. Make sure that the service reports the state
   `unpaired`. `musegadget info` shows a node identity and
   `paired: no`. The service log repeats the message "not paired;
   run `musegadget pair` to set up." An SDK token must be in
   position before you continue. Deliver the token through an
   existing trusted channel. In this fleet, the channel is SSH, and
   the destination is `/var/lib/musegadget/sdk_token`. Never print
   the token. Never paste the token in a place that a log can
   record.
2. **Do a check of the Bluetooth adapter first.** `musegadget
   doctor` must show Bluetooth OK *before* you open a window. A USB
   dongle can enumerate correctly and still be dead. On this fleet,
   the dongles showed a zeroed Bluetooth address. The kernel
   firmware package for their chipset was not installed. The
   installation of the package and a reload of the driver brought
   the adapter up. Do the check. Do not assume.
3. **Open the pairing window.** On the host, operate
   `sudo musegadget pair` as a detached process. A dropped SSH
   session then cannot stop the pair process. The log must show
   both `GATT service registered` and
   `advertising as MuseGadgetXXXXXX`. Each host advertises under
   its own per-device name. The window stays open for approximately
   ten minutes. **A reboot of the host closes the window, and no
   message shows the closure.**
4. **The owner claims it.** In the Muse app, go to Settings →
   Devices → Developer mode → Add Device. Select the advertised
   name. There is no code on the host side. The selection by the
   owner *is* the approval. Make sure that the name is the host
   that you intend to claim. Only one window is open at a time. Two
   open windows can cause a claim of the wrong machine.
5. **Do two checks.** In the device list of the app, the device
   shows online under its node identity. On the host,
   `musegadget doctor` shows **Pairing: device tokens are saved**.
   The service journal shows the established session and the
   registered gadget. A stronger proof comes later at no cost.
   After the next reboot of the host, the service registers again
   on its own. A pairing that survives a reboot is a pairing that
   is complete.

## The caution, in the tool's own words

`musegadget pair` prints the text below before the command opens
the window. Read the text as the literal terms of the claim:

> **Security warning.** Pairing gives Muse the permissions of the
> configured Linux account. By default, Muse can run commands and
> read, write or delete files on this computer without asking each
> time. This can expose private data or cause data loss. Only pair
> with a Muse you trust.

Operate the service under a dedicated account. Choose the
permissions of that account on purpose. If that account has sudo,
Muse has root in effect. Decide that fact in advance. Do not
discover that fact later. Treat the pairing window as a credential
ceremony. Open the window deliberately. The owner claims the device
immediately and in person. Never leave a window open for a later
claim. Never open a window on a machine that you do not own.

## Failure notes, generalized from the record

- **A destroyed OS takes its pairing with it.** The pairing is
  state on the host. The pairing is not a property of the hardware.
  An installer accident erased the OS of one fleet server. After
  the new installation, the server came back with a *new* gadget
  identity. The operator claimed the new identity from the start.
  The old identity stays in the device list as permanently offline.
  Do not chase the old identity. Claim the new identity and
  continue.
- **A closed window looks like an absent device.** If the advertised
  name does not appear in the app, the window has probably timed
  out. A reboot of the host is the other possible cause. A reboot
  also erases the pair process and its `/tmp` log. Operate
  `musegadget pair` again. Make sure that the advertising line is
  in the *fresh* log. Only then draw a conclusion about Bluetooth.
- **Gadget health and SSH health are separate facts.** A stale SSH
  agent or a broken relay says nothing about the gadget. A healthy
  gadget says nothing about SSH. Diagnose each system with its own
  tool. Use `musegadget doctor` for the gadget. Use a fresh SSH
  connection for SSH.
- **Doctor warnings can be cosmetic.** The doctor on each fleet
  server carries a standing warning. The warning concerns retired
  root CAs in the system trust store. The gadget connects and
  registers although the warning is present. Read each warning and
  classify the warning. Chase only the warnings that gate the step
  in progress.
