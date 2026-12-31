# Networking — design and replication playbook

How the fleet's network is built, written to be followed: each step
ends with the check that proves it worked. Placeholders like
`<server-vlan>` are deliberate — substitute your own values. The one
addressing table below uses documentation values throughout.

## Requirements

Before starting, you need:

- A managed switch with 10G ports, LACP (802.3ad) port-channels, and
  802.1Q trunks
- A dedicated **server VLAN** — the fleet lives on its own segment,
  apart from client and management traffic
- Control of DHCP on that VLAN (the netboot service becomes its only
  DHCP server; whatever serves it today must be retired from it)
- A **management network** for the BMCs, reachable from your admin
  host but not routed from the server VLAN
- Endpoints for NTP, syslog, and SNMP-based monitoring
- A remote-reach path into the LAN (VPN, jump host, or equivalent) —
  fleet work is done over the network, not at the rack

## Example addressing (documentation values)

| Role | Example |
|---|---|
| Server segment | `10.20.80.0/24` |
| Gateway | `10.20.80.1` |
| Netboot service | `10.20.80.14` |
| Node 1–4 data addresses | `10.20.80.202 / .204 / .206 / .208` |
| DHCP pool (netboot) | `10.20.80.100–.253`, 12 h leases |
| Management network | `10.20.1.0/24` (BMCs live here) |

## The switch pattern (per server)

- **BMC port:** access port on the management VLAN, `spanning-tree
  portfast`. Nothing else — the BMC is a management device, not a
  server NIC.
- **Data ports:** 2× 10G members of one LACP port-channel, configured
  as a **trunk**:
  - Native VLAN = `<server-vlan>` (the server's traffic is untagged)
  - Allowed list = `<server-vlan>` **only** — never `allowed vlan all`
  - The same QoS service-policy pair as every other server bundle
    (an input marking policy + an output queuing policy)
  - **`no port-channel standalone-disable`** on the bundle — the IOS
    XE equivalent of *lacp suspend-individual*. This is load-bearing:
    it lets a single bundle member forward on its own, which is the
    only way a server can PXE-boot during firmware work, before its
    OS bond exists to negotiate LACP.
- Trunk settings go on the **member ports before channelizing**, so a
  member never comes up with the wrong shape.

## The server pattern

- 802.3ad bond over both 10G links; the server VLAN is native
  (untagged) on the bond
- Static addresses for the nodes (see the table) — infrastructure
  doesn't take DHCP leases
- The **netboot container is the segment's only DHCP server**: known
  machines get per-MAC pins, everything else gets the pool. Standing
  rule, enforced by the container at startup: **no `pxe-service`
  lines in its DHCP config, ever** — PXE-mode offers make these
  firmwares park after the DHCP ACK (see
  [netboot.md](netboot.md)).

## The firewall pattern (least privilege, named objects)

The server segment can reach almost nothing by default. Each permit
is a named policy between named objects — no any-any rules:

- `<servers>` → NTP service (the house clock source)
- `<servers>` → syslog service (the log collector)
- `<monitoring>` → `<servers>` (SNMPv3 polling)
- `<admin-host>` → `<servers>` Kubernetes API port

If a new workload needs a new flow, it gets its own named policy the
same way — and the rendered config is diffed before and after the
change to prove nothing else moved.

## IOS XE management discipline

On IOS XE switches, channels are not interchangeable:

- **NETCONF** for configuration changes *and* their verification —
  structured edits, per-operation errors, and a get-config read-back
  as the diff. Candidate workflow (with the candidate datastore
  enabled): lock running → lock candidate → edit candidate →
  validate → commit → unlock, then persist with the vendor's
  save-config RPC (`cisco-ia`). Client discipline: wait for the
  server's hello before sending your own; the server drops sessions
  whose client speaks first.
- **RESTCONF** for quick reads and status.
- **SSH CLI** for diagnostics and anything the YANG models don't
  cover (show/platform commands) only.
- **Serial console is emergency-only** — its read path can corrupt
  output, and it has silently dropped a config line before now.
- **Log out of every session explicitly.** Sessions left to die by
  timeout accumulate on the VTY lines; enough of them and the switch
  refuses new sessions entirely.

## Replication playbook

One server at a time. Back up the switch config before the first
change of a session, and work one bundle at a time — never two.

1. **Stage the ports.** Configure the BMC port (access, management
   VLAN, portfast) and both data members (trunk shape above, no
   channel-group yet).
   *Verify:* config read-back shows the intended stanzas and nothing
   else changed.
2. **Plug in and learn the MACs.** Power the server; read the BMC and
   data MAC addresses from the switch MAC table and write them into
   your staging files.
   *Verify:* all three MACs appear on the expected ports.
3. **Bring the BMC up first.** Address it (reservation or static),
   record-first credentials, observability baseline — per the
   [bring-in runbook](bring-in-runbook.md).
   *Verify:* monitoring polls the BMC cleanly; a syslog test event
   arrives at the collector.
4. **Register the server with netboot.** Add its per-MAC registry
   entry (state `inventory`) and DHCP pins; deploy; fetch-test every
   served file from a client position on the segment.
   *Verify:* a DHCP probe for the server's MAC returns exactly one
   offer, with the right bootfile and **no option 43**.
5. **Channelize.** Add the member ports to the port-channel.
   *Verify:* bundle state shows both members bundled (`P`), the
   port-channel is a trunk with the right native/allowed VLANs, and
   `no port-channel standalone-disable` is present.
6. **Install over the network.** Network-first boot order; let the
   unattended install run; flip the registry to `installed-local`
   and read the served answer back.
   *Verify:* the node answers on its static address, the bond shows
   both links up, and the registry read-back says `installed-local`.
7. **Prove the standalone leg.** With the OS down (firmware screen),
   confirm one bundle member still forwards — this is the PXE path
   step 5's setting buys you.
   *Verify:* the node reaches the netboot service from firmware and
   chain-boots to its local disk.
8. **Open the firewall permits.** Apply the four named policies
   above for the new node.
   *Verify:* rendered-config diff shows only the new policies; NTP
   sync, syslog arrival, and the monitoring poll all succeed from
   the node's real addresses; house egress for everything else is
   unchanged.

Repeat per server. The pattern is the deliverable: node four should
be indistinguishable from node one.
