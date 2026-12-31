# Bring-in runbook

How a new node joins the fleet. The order is the point: **BMC first,
observability before firmware, credentials recorded before they are
applied.** One box end-to-end before starting the next — it keeps every
proof attributable to one machine.

## 0. Physical

Rack, power (both PSUs), BMC cable, both data cables to the staged
switch ports.

## 1. Switch — standalone ports first

Back up the switch config. Apply only this box's BMC and member-port
stanzas — no channel-group yet. An install leg cannot speak LACP; a
leg in firmware must forward standalone (see
[hardware.md](hardware.md)). Learn the BMC and data MAC addresses from
the switch MAC table at plug-in and write them into the staging files.

## 2. BMC first contact — record-first, always

Generate the new BMC admin password and the dedicated automation
account's password, **write both to the credential vault and read them
back — then apply them.** Never change-then-record: a run that changes
a credential and aborts before recording it leaves the value
unrecoverable. (This rule exists because exactly that happened once.)
Take the BMC config backup; its passphrase goes to the vault first too.

Set the DHCP reservation and DNS name for the BMC.

> If a BMC arrives holding an address that belongs to another live
> BMC, do not let both answer on the wire. Reach the new one over an
> isolated path, do the record-first credential work, renumber it, and
> verify the read-back before treating it as live.

## 3. BMC baseline — before firmware

Land the observability baseline on whatever firmware the box shipped
with, and verify data is actually flowing, so the box is monitorable
through everything after:

- NTP to the house clock source
- Syslog forwarding to the collector — prove arrival with a real event
  in the collector's per-source log, not just a "sent" setting
- SNMP into the monitoring system, with a clean poller run (zero
  errors) as the exit criterion
- Event log and sensors readable

Firmware quirks on this platform (XCC): the SNMP agent is **SNMPv3-only
in practice** (v2c never answers), and SNMP enable is **silently gated
on non-empty sysContact/sysLocation** — set both first, or the enable
silently does nothing.

Note the BMC password expiry: this platform expires all BMC passwords
~90 days out. Record the date when the passwords are set; rotation is
a calendar item, record-first like everything else.

## 4. Firmware

BMC firmware first, then UEFI, respecting the vendor's prerequisite
chain (UEFI releases here require minimum BMC levels, and each UEFI
step can require the previous one). Verify versions by read-back after
each flash, and re-verify the monitoring baseline still polls before
moving on.

## 5. Netboot plumbing

Register the node's MACs in the netboot registry with state
`inventory`; add its DHCP pins; deploy the generated files into the
served tree with the service ownership the TFTP daemon requires; prove
every file by actually fetching it from a client position on the
segment. See [netboot.md](netboot.md).

## 6. Install

Power on and let the unattended install run to full completion —
payload fetch *and* first-boot phone-home. Then flip the registry
state to `installed-local`, regenerate, redeploy, and **verify the new
state by reading the served answer back**. The flip is not done until
the read-back says so (see [operating-principles.md](operating-principles.md)
for what happens when it isn't).

## 7. Bond and bundle

Confirm the OS bond is up, then channelize the switch ports. Verify
the bundle, both legs, and the node's reachability before continuing.

## 8. Power profile

Apply the locked standard from [hardware.md](hardware.md) — Custom
Mode first, then the attribute group — reboot, and read back the live
attributes.

## 9. OS services and monitoring

Time, syslog, SNMP on the host; enroll the host in monitoring; prove a
clean poll.

## 10. Acceptance sweep

Diff the finished node against a reference node across the **full**
configuration pattern — firmware attributes, boot order, OS tuning,
services — not just the settings this run intended to change. The
attribute you didn't diff is the one that differs.
