# Networking — design and replication playbook

This document describes the design of the fleet network. It also gives the procedure to copy the design to a new server. Each step of the procedure ends with the check for that step. Do the check before you continue. Text in angle brackets, for example `<server-vlan>`, is a placeholder. Replace each placeholder with your own value. The addressing table in this document uses documentation values only.

## Requirements

Before you start, you must have these items:

- A managed switch with 10G ports, LACP (802.3ad) port-channels, and 802.1Q trunks
- A dedicated **server VLAN**. The fleet uses its own network segment. The segment is separate from client traffic and management traffic.
- Control of DHCP on that VLAN. The netboot service becomes the only DHCP server on the VLAN. Remove any other DHCP server from the VLAN.
- A **management network** for the BMCs. The admin host can reach the management network. The server VLAN has no route to the management network.
- Endpoints for NTP, syslog, and SNMP monitoring
- A path for remote access to the LAN, for example a VPN or a jump host. Operators do the fleet work through the network. Operators do not work at the rack.

## Example addressing (documentation values)

| Role | Example |
|---|---|
| Server segment | `10.20.80.0/24` |
| Gateway | `10.20.80.1` |
| Netboot service | `10.20.80.14` |
| Node 1–4 data addresses | `10.20.80.202 / .204 / .206 / .208` |
| DHCP pool (netboot) | `10.20.80.100–.253`, 12 h leases |
| Management network | `10.20.1.0/24` (BMCs are on this network) |

## The switch pattern (per server)

- **BMC port:** an access port on the management VLAN, with `spanning-tree portfast`. Do not add other configuration to the BMC port. The BMC is a management device. The BMC is not a server NIC.
- **Data ports:** 2 member ports of one LACP port-channel. Each port is 10G. Set the member ports as a **trunk**:
  - Native VLAN = `<server-vlan>`. The traffic of the server is untagged.
  - Allowed list = `<server-vlan>` **only**. Do not use `allowed vlan all`.
  - The same pair of QoS service policies as every other server bundle. The pair has one input policy that marks traffic and one output policy for queues.
  - **`no port-channel standalone-disable`** on the bundle. This command is the IOS XE equivalent of *lacp suspend-individual*. This setting is critical. The setting lets one bundle member send traffic without the other member. A server can PXE-boot only in this mode during firmware work. At that time, the OS bond does not exist, and the server cannot negotiate LACP.
- Set the trunk configuration on the **member ports before you add the ports to the channel**. A member port then never starts with an incorrect trunk configuration.

## The server pattern

- One 802.3ad bond over both 10G links. The server VLAN is native on the bond, so the traffic is untagged.
- Static addresses for the nodes. Refer to the table in this document. Infrastructure does not use DHCP leases.
- The **netboot container is the only DHCP server on the segment**. The container gives a per-MAC pin to each known machine. The container gives an address from the pool to all other machines. One rule always applies. The container enforces the rule at startup: **no `pxe-service` lines in the DHCP configuration, at any time**. Offers in PXE mode cause these firmwares to stop after the DHCP ACK. Refer to [netboot.md](netboot.md).

## The firewall pattern (least privilege, named objects)

By default, the server segment can reach almost nothing. Each permit is a named policy between named objects. Do not use any-any rules.

- `<servers>` → NTP service (the house clock source)
- `<servers>` → syslog service (the log collector)
- `<monitoring>` → `<servers>` (SNMPv3 polling)
- `<admin-host>` → `<servers>` Kubernetes API port

Give each new flow its own named policy. Use the same pattern for every new workload. After each change, compare the rendered configuration with the configuration before the change. The comparison must show that only the new policy is different.

## IOS XE management discipline

On IOS XE switches, the management channels have different functions. Do not use the channels for other functions.

- **NETCONF** for configuration changes and for the verification of the changes. NETCONF gives structured edits and one error message for each operation. A get-config read-back gives the difference. The candidate workflow uses the candidate datastore. Do these steps in order: lock running, lock candidate, edit candidate, validate, commit, unlock. Then persist the configuration with the save-config RPC of the vendor (`cisco-ia`). Wait for the hello message from the server before you send your hello message. The server closes a session if the client speaks first.
- **RESTCONF** for quick reads and status.
- **SSH CLI** for diagnostics and for functions that the YANG models do not cover, for example show and platform commands. Do not use the SSH CLI for other functions.
- **Serial console is for emergencies only.** The read path of the serial console can corrupt output. The serial console also dropped one configuration line in the past, and the error gave no message.
- **Log out of every session explicitly.** A session that ends by timeout stays on a VTY line. Many dead sessions use all VTY lines. The switch then refuses all new sessions.

## Replication playbook

Work on one server at a time. Make a backup of the switch configuration before the first change of a session. Work on one bundle at a time. Do not work on two bundles at the same time.

1. **Stage the ports.** Set the BMC port: access mode, the management VLAN, and portfast. Set both data member ports: the trunk configuration from this document, but no channel-group at this step.
   *Verify:* the configuration read-back shows the correct stanzas. The read-back shows no other change.
2. **Connect the cables and learn the MAC addresses.** Power on the server. Read the BMC MAC address and the data MAC addresses from the MAC table of the switch. Write the MAC addresses into your staging files.
   *Verify:* all three MAC addresses appear on the correct ports.
3. **Bring the BMC up first.** Give the BMC an address, by reservation or by static configuration. Record the credentials before you use the credentials. Set the observability baseline. Follow the [bring-in runbook](bring-in-runbook.md).
   *Verify:* the monitoring system polls the BMC and the polls show no errors. A syslog test event arrives at the collector.
4. **Register the server with netboot.** Add the registry entry for the MAC address of the server, with state `inventory`. Add the DHCP pins. Deploy the change. Do a fetch test of every served file from a client position on the segment.
   *Verify:* a DHCP probe for the MAC address of the server gives exactly one offer. The offer has the correct bootfile and **no option 43**.
5. **Add the ports to the channel.** Add the member ports to the port-channel.
   *Verify:* the bundle state shows both members in state bundled (`P`). The port-channel is a trunk with the correct native VLAN and the correct allowed VLANs. The configuration contains `no port-channel standalone-disable`.
6. **Install over the network.** Set the boot order to network first. Let the unattended install complete. Set the registry state to `installed-local`. Read the served answer back.
   *Verify:* the node answers on its static address. The bond shows both links up. The registry read-back shows `installed-local`.
7. **Prove the standalone leg.** Stop the OS and open the firmware screen. Make sure that one bundle member still sends traffic. Step 5 sets this PXE path.
   *Verify:* the node reaches the netboot service from firmware. The node chain-boots to its local disk.
8. **Open the firewall permits.** Apply the four named policies in this document for the new node.
   *Verify:* the comparison of the rendered configuration shows only the new policies. NTP synchronization, syslog arrival, and the monitoring poll succeed from the real addresses of the node. House egress for all other traffic does not change.

Repeat the procedure for each server. The pattern is the deliverable. Node four must be identical to node one.
