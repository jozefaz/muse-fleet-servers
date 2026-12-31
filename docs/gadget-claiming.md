# Claiming the servers into Muse as gadgets

Each fleet server also runs the **Muse Gadget** service, and each
was claimed into the operator's Muse as a paired device. This is
the playbook for doing that — and for understanding what a claim
actually hands over.

## What a claimed gadget gives Muse

A paired gadget is a **LAN-local vantage on that host**: Muse can
run commands and work with files on the machine through the gadget
service, over a connection the service itself dials out and keeps
registered. It does not depend on whatever remote-access path you
normally use to reach the LAN — SSH relays, VPNs, and tunnels can
all be down while the gadget on a server is still reachable from
inside the network. That independence is why the fleet servers were
claimed early in their bring-in: once a node is a gadget, it is a
beachhead for reaching everything else on its segment.

The vantage has a hard edge, and it is worth stating plainly:
**a gadget sees the network from its own host's seat, under that
segment's firewall rules.** A server on the server VLAN whose
firewall policy gives it no route to the management LAN cannot
reach the BMCs through its gadget, however healthy the pairing is.
Claiming a host gives you the host — and exactly the network view
the host already had.

## The two patterns used here

**Bare-host service (the fleet servers).** The gadget SDK is
installed directly on the server's OS as a systemd service, running
as a dedicated non-root account. Its state — device identity,
pairing, and the SDK token — lives in `/var/lib/musegadget`, with
the token root-only (`0600`).

**SDK-only container (the Docker host elsewhere in the lab).** The
same service runs alone in a container (Debian + systemd as PID 1)
whose only job is to be a gadget. The SDK install and the state
directory are bind-mounted from the host's persistent storage, so
the device identity and pairing live in the binds, not the
container: recreate the container and the gadget comes back as
itself. No inbound ports are published; the service dials out.
Two container-specific notes from building it: the installer stops
cleanly at a token/pairing gate when run with `--no-pair`, so the
install and the claim can be separate steps; and BLE pairing needs
a Bluetooth adapter the container can actually see — a host with
no adapter stops at that gate until one is passed through.

## The claim, step by step

Done **one host at a time**, in this order:

1. **Install and stop at the gate.** Install the SDK, enable the
   service, and confirm it reports itself unpaired:
   `musegadget info` shows a node identity and `paired: no`, and
   the service log repeats "not paired; run `musegadget pair` to
   set up." An SDK token must be in place (delivered over an
   existing trusted channel — here, piped over SSH into
   `/var/lib/musegadget/sdk_token`). Never print it, never paste
   it anywhere it will be logged.
2. **Pre-flight the Bluetooth adapter.** `musegadget doctor` must
   show Bluetooth OK *before* you open a window. A USB dongle can
   enumerate perfectly and still be dead — on this fleet the
   dongles came up with a zeroed Bluetooth address because the
   kernel firmware package for their chipset wasn't installed;
   installing it and reloading the driver brought the adapter up.
   Check, don't assume.
3. **Open the pairing window.** On the host:
   `sudo musegadget pair`, run detached so a dropped SSH session
   doesn't take it with it. The log must confirm both
   `GATT service registered` and
   `advertising as MuseGadgetXXXXXX` (each host advertises under
   its own per-device name). The window lives for roughly ten
   minutes, and **any reboot of the host closes it silently**.
4. **The owner claims it.** In the Muse app: Settings → Devices →
   Developer mode → Add Device → pick the advertised name. There is
   no code on the host side; the owner's pick *is* the approval.
   Confirm the name you pick is the host you intended — this is
   why only one window is ever open at a time: two open windows
   invite claiming the wrong machine under the wrong expectation.
5. **Verify, twice.** In the app/device list, the device shows
   online under its node identity. On the host,
   `musegadget doctor` shows **Pairing: device tokens are saved**,
   and the service journal shows the session established and the
   gadget registered. The stronger proof comes later and for free:
   after the host's next reboot, the service re-registers on its
   own — a pairing that survives a reboot is a pairing that
   actually landed.

## The caution, in the tool's own words

`musegadget pair` prints this before it opens the window, and it
should be read as the literal terms of the claim:

> **Security warning.** Pairing gives Muse the permissions of the
> configured Linux account. By default, Muse can run commands and
> read, write or delete files on this computer without asking each
> time. This can expose private data or cause data loss. Only pair
> with a Muse you trust.

So: run the service as a dedicated account whose permissions you
have chosen on purpose (if that account has sudo, Muse effectively
has root — decide that, don't discover it). Treat the pairing
window as a credential ceremony: opened deliberately, claimed
immediately by the owner personally, never left advertising "for
later," and never opened on a machine you don't own.

## Failure notes, generalized from the record

- **A destroyed OS takes its pairing with it.** The pairing is
  state on the host, not a property of the hardware. When one
  fleet server's OS was wiped by an installer accident and
  reinstalled, it came back as a *new* gadget identity and had to
  be re-claimed from scratch; the old identity sits in the device
  list as permanently offline. Don't chase the ghost — claim the
  new identity and move on.
- **A closed window looks like an absent device.** If the
  advertised name doesn't appear in the app, the window has most
  likely timed out or the host rebooted (which also wipes the
  pair process and its `/tmp` log). Re-run `musegadget pair` and
  verify the advertising line in the *fresh* log before concluding
  anything about Bluetooth.
- **Gadget health and SSH health are separate facts.** A stale
  SSH agent or a broken relay says nothing about the gadget, and
  a green gadget says nothing about SSH. Diagnose each with its
  own tool: `musegadget doctor` for the gadget, a fresh SSH
  connection for SSH.
- **Doctor warnings can be cosmetic.** The fleet's doctors carry a
  standing warning about retired root CAs in the system trust
  store; the gadget connects and registers regardless. Read
  warnings, classify them, and only chase the ones that gate the
  step you're on.
