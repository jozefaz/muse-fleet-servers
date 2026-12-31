# Bring-in runbook

This runbook shows how a new node joins the fleet. The order is the
point: **BMC first, observability before firmware, and credentials
recorded before you apply them.** Complete one box before you start
the next box. Thus, each proof belongs to one machine.

## 0. Physical

1. Install the node in the rack.
2. Connect the power cables to both PSUs.
3. Connect the BMC cable.
4. Connect both data cables to the staged switch ports.

## 1. Switch — standalone ports first

1. Make a backup of the switch configuration.
2. Apply only the BMC stanza and the member-port stanzas for this
   box.
3. Do not add a channel group now.
4. Read the BMC MAC address and the data MAC addresses from the
   switch MAC table at plug-in.
5. Write the addresses into the staging files.

An install leg cannot use LACP. A leg in firmware must forward as a
standalone port (see [hardware.md](hardware.md)).

## 2. BMC first contact — record-first, always

1. Generate the new BMC admin password.
2. Generate the password for the dedicated automation account.
3. **Write both passwords to the credential vault.**
4. **Read both passwords back from the vault.**
5. **Then apply the passwords.**
6. Write the passphrase for the BMC configuration backup to the
   vault.
7. Make a backup of the BMC configuration.
8. Set the DHCP reservation and the DNS name for the BMC.

Never change a credential before you record the credential. A run
that changes a credential and stops before the record leaves the
value unrecoverable. This rule exists because that sequence occurred
one time in the past.

> If a new BMC has an address that belongs to another live BMC, do
> not let both BMCs answer on the wire. Connect to the new BMC
> through an isolated path. Do the record-first credential work.
> Change the address of the new BMC. Read the address back. Make
> sure that the read-back shows the new address. Only then treat
> the new BMC as live.

## 3. BMC baseline — before firmware

Install the observability baseline on the firmware that the box has
at delivery. Make sure that data flows. The box must stay
monitorable through all later steps:

- NTP: use the house clock source.
- Syslog: forward syslog messages to the collector. Prove arrival
  with a real event in the per-source log of the collector. A "sent"
  setting alone is not proof.
- SNMP: add the BMC to the monitoring system. The exit criterion is
  one clean poller run with zero errors.
- Event log and sensors: make sure that you can read them.

Firmware quirks on this platform (XCC): the SNMP agent is
**SNMPv3-only in practice**. SNMPv2c never answers. The SNMP enable
function is **silently gated on non-empty sysContact and sysLocation
values**. Set both values first. If the values are empty, the enable
function does nothing and gives no message.

NOTE: This platform expires all BMC passwords after approximately
90 days. The password record includes the date of the change.
Password rotation is a calendar item. Rotation uses the record-first
rule.

## 4. Firmware

1. Update the BMC firmware first.
2. Update the UEFI firmware second.
3. Follow the prerequisite chain of the vendor.
4. After each flash, read the version back.
5. Before you continue, make sure that the monitoring baseline
   still polls.

UEFI releases on this platform require minimum BMC levels. Each
UEFI step can require the previous step.

## 5. Netboot plumbing

1. Register the MAC addresses of the node in the netboot registry
   with the state `inventory`.
2. Add the DHCP pins for the node.
3. Install the generated files into the served tree.
4. Set the ownership of the files to the service identity that the
   TFTP daemon requires.
5. Fetch each file from a client position on the segment. This
   fetch is the proof.

See [netboot.md](netboot.md) for the design of the service.

## 6. Install

1. Power on the node.
2. Let the unattended install operate to full completion.
   Completion includes the payload fetch and the first-boot
   phone-home.
3. Change the registry state to `installed-local`.
4. Generate the configuration files again.
5. Install the configuration files again.
6. **Read the served answer back. Make sure that the answer shows
   the new state.**

The state change is not complete until the read-back shows the new
state. See [operating-principles.md](operating-principles.md) for
the result when the read-back does not show the new state.

## 7. Bond and bundle

1. Make sure that the OS bond is up.
2. Channelize the switch ports.
3. Make sure that the bundle and both legs are up.
4. Make sure that the node answers on the network.

## 8. Power profile

1. Set Custom Mode first. The locked standard is in
   [hardware.md](hardware.md).
2. Apply the attribute group.
3. Reboot the node.
4. Read back the live attributes.

## 9. OS services and monitoring

1. Set the time source on the host.
2. Set syslog forwarding on the host.
3. Set SNMP on the host.
4. Add the host to the monitoring system.
5. Make sure that one poll completes with zero errors.

## 10. Acceptance sweep

1. Compare the finished node with a reference node.
2. Compare the **full** configuration pattern: firmware attributes,
   boot order, OS tuning, and services.
3. Do not compare only the settings that this run changed.

The attribute that you do not compare is the attribute that differs.
