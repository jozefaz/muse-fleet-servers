# The fleet in OSI layers

The same setup as the other guides, drawn seven times — once per OSI
layer, physical at the bottom, applications at the top. Every diagram
is Mermaid, so it renders in place on GitHub. Addressing follows the
documentation scheme from [networking.md](networking.md): example
values throughout, placeholders where a site would substitute its
own.

## Layer 1 — Physical

Four 1U nodes, one switch, one firewall. Each node has three cables:
a pair of 10G direct-attach links for data and a single 1G copper
drop for its BMC. Power is dual-PSU per node, so a single feed or
supply failure is a non-event.

```mermaid
flowchart TD
  subgraph FLEET["Fleet nodes, 1U each, dual PSU"]
    N1["Node 1"]
    N2["Node 2"]
    N3["Node 3"]
    N4["Node 4"]
  end
  SW["Core switch"]
  FW["Firewall and router"]
  ADM["Admin and monitoring host, house LAN"]
  N1 -->|"2x 10G DAC, data"| SW
  N2 -->|"2x 10G DAC, data"| SW
  N3 -->|"2x 10G DAC, data"| SW
  N4 -->|"2x 10G DAC, data"| SW
  N1 -->|"1G copper, BMC"| SW
  N2 -->|"1G copper, BMC"| SW
  N3 -->|"1G copper, BMC"| SW
  N4 -->|"1G copper, BMC"| SW
  SW -->|"10G uplink"| FW
  FW -->|"house LAN"| ADM
```

## Layer 2 — Data link

The two 10G links become one LACP port-channel on the switch and one
802.3ad bond on the host; the trunk shape (native = server VLAN,
allowed = that VLAN only) is set on the member ports before
channelizing. The BMC stays a plain access port with portfast. The
bundle's no-standalone-disable setting is what lets a single leg
forward on its own, so a node in firmware can still PXE-boot before
its OS bond exists to negotiate LACP.

```mermaid
flowchart TD
  subgraph HOST["On each node"]
    NIC1["Data NIC 1"]
    NIC2["Data NIC 2"]
    BOND["bond0, 802.3ad"]
    BMCN["BMC NIC"]
    NIC1 --- BOND
    NIC2 --- BOND
  end
  subgraph SWITCH["On the switch"]
    PO["Port-channel, trunk, native = server VLAN, allowed = server VLAN only"]
    BP["BMC port, access, portfast, management VLAN"]
  end
  BOND <-->|"LACP, both legs bundled"| PO
  BMCN --- BP
  PXE["Firmware PXE: no standalone-disable on the bundle, so one leg forwards alone before the bond exists"]
  PO -.- PXE
```

## Layer 3 — Network

Nodes take static addresses on the server VLAN; the BMCs live on the
separate management LAN. The netboot service is the VLAN's only DHCP
server (pool plus per-MAC pins). Everything off-segment goes through
the gateway, where the only permits are the named, least-privilege
ones from [networking.md](networking.md). The cluster's pod and
service networks ride inside the same fabric, and Ceph replication
and heartbeat traffic crosses the same bonds — there is no second
storage network.

```mermaid
flowchart TD
  subgraph SEG["Server VLAN, 10.20.80.0/24"]
    N1["Node 1, 10.20.80.202"]
    N2["Node 2, 10.20.80.204"]
    N3["Node 3, 10.20.80.206"]
    N4["Node 4, 10.20.80.208"]
    NB["Netboot, 10.20.80.14, the VLAN's only DHCP server"]
  end
  subgraph CLUSTER["Inside the cluster, on the same nodes"]
    POD["Pod network, 10.42.0.0/16"]
    SVC["Service network, 10.43.0.0/16"]
  end
  subgraph MGMT["Management LAN, 10.20.1.0/24"]
    BMC["BMCs, 10.20.1.236 to .239"]
    MON["Monitoring host"]
    ADM["Admin host"]
  end
  GW["Gateway and firewall, 10.20.80.1"]
  NTP["House NTP source"]
  SYS["Syslog collector"]
  NB -->|"DHCP pool, per-MAC pins, bootfiles"| N1
  N1 --> GW
  N2 --> GW
  N3 --> GW
  N4 --> GW
  GW -->|"permit, servers to NTP"| NTP
  GW -->|"permit, servers to syslog"| SYS
  MON -->|"permit, SNMPv3 polls to servers and BMCs"| N2
  ADM -->|"permit, K8s API only"| N1
  N1 <-->|"Ceph replication and cluster traffic, same fabric"| N3
  N2 --- POD
  N2 --- SVC
  BMC --- MON
  N4 ~~~ POD
  SVC ~~~ BMC
```

## Layer 4 — Transport

The ports that actually carry the fleet. Cluster control (API, etcd,
kubelet), Ceph's messenger traffic (MON and OSD ranges) and the RGW
HTTP endpoint, the management plane (SSH for diagnostics, NETCONF
for switch configuration, SNMPv3 polling), and the house services
everything depends on. The voice service's NodePort is the example
tenant exposure: any node answers it.

```mermaid
flowchart TD
  subgraph CONTROL["Cluster control"]
    ADM["Admin host"]
    API["K8s API server"]
    E1["etcd member"]
    E2["etcd member"]
    KL["kubelet, every node"]
    ADM -->|"TCP 6443, API"| API
    API -->|"TCP 2379, etcd client"| E1
    E1 <-->|"TCP 2380, etcd peer"| E2
    API -->|"TCP 10250, kubelet"| KL
  end
  subgraph CEPHT["Ceph transport"]
    CLI["Clients and CSI plugins"]
    MONP["MONs"]
    OSDP["OSDs"]
    RGWP["RGW gateways"]
    CLI -->|"TCP 3300 and 6789, messenger v2 and v1"| MONP
    CLI -->|"TCP 6800-7300"| OSDP
    CLI -->|"TCP 80, S3 over HTTP, in-cluster"| RGWP
  end
  subgraph MGMTT["Management transport"]
    OP["Operator"]
    SWP["Switch"]
    MONH["Monitoring host"]
    AG["SNMP agents, nodes and BMCs"]
    OP -->|"TCP 22, SSH diagnostics"| SWP
    OP -->|"TCP 830, NETCONF config"| SWP
    MONH -->|"UDP 161, SNMPv3 polls"| AG
  end
  subgraph HOUSET["House services"]
    ND["Nodes and BMCs"]
    NTPP["NTP source"]
    SYSP["Syslog collector"]
    ND -->|"UDP 123"| NTPP
    ND -->|"UDP 514"| SYSP
  end
  VOICE["Voice TTS service, tenant example"]
  ADM2["Any client of the service"]
  ADM2 -->|"TCP 30802, NodePort"| VOICE
  KL ~~~ CLI
  RGWP ~~~ OP
  AG ~~~ ND
  SYSP ~~~ ADM2
```

## Layer 5 — Session

Sessions are deliberate here, not ambient. Switch work happens in
SSH or NETCONF sessions that are opened for one change and closed
with an explicit logout — sessions left to die accumulate on the
switch's VTY lines. NETCONF follows its own handshake discipline:
wait for the server's hello, then lock, edit, validate, commit.
Ceph clients hold cephx-authenticated messenger sessions to the MONs
and OSDs and reconnect them on failure; API access is a TLS session
carrying the operator's kubeconfig identity. Each node's gadget
agent pairs once, through a short claim window opened on the node,
and the pairing then persists.

```mermaid
flowchart TD
  subgraph SWITCHS["Switch sessions"]
    OP["Admin host"]
    SWS["Switch"]
    OP -->|"SSH session, explicit logout at the end"| SWS
    OP -->|"NETCONF session: hello first, then lock, edit, validate, commit"| SWS
  end
  subgraph APIS["Cluster sessions"]
    KC["kubectl client"]
    API5["K8s API server"]
    KC -->|"API session, TLS, kubeconfig identity"| API5
  end
  subgraph CEPHS["Ceph sessions"]
    CSI["CSI node plugin"]
    MONS["MONs"]
    OSDS["OSDs"]
    CSI -->|"cephx auth handshake"| MONS
    MONS -->|"session key and capabilities granted"| CSI
    CSI -->|"messenger sessions, reconnect on failure"| OSDS
  end
  subgraph PAIR["Gadget pairing"]
    OP2["Operator"]
    GA["Gadget agent on each node"]
    OP2 -->|"claim window opened on the node, claim, then a persistent paired session"| GA
  SWS ~~~ KC
  API5 ~~~ CSI
  OSDS ~~~ OP2
  end
```

## Layer 6 — Presentation

Encryption and encoding, where the fleet's one standing workaround
lives. TLS (certificates from the internal CA) covers the API, the
management planes, and the vault; SNMPv3 runs authPriv — SHA
authentication, AES privacy — because the BMC agents are v3-only in
practice. Ceph's cephx keys are the sharp edge: Tentacle mints
aes256k keys, which kernel clients before Linux 7.0 cannot parse, so
exactly two kernel-facing CSI node keys stay on the legacy aes
format. The full story is in
[ceph-kernel-key-types.md](ceph-kernel-key-types.md). On the APIs,
the encodings are YAML for manifests, JSON over REST for the switch
and cluster tooling, and S3's HTTP/XML at the object gateway.

```mermaid
flowchart TD
  subgraph TLSG["Encryption in transit"]
    PLAIN["Plaintext inside the host"]
    WIRE["Ciphertext on the wire"]
    CA["Internal CA"]
    PLAIN -->|"TLS 1.3"| WIRE
    CA -.-|"issues server and client certs"| PLAIN
  end
  subgraph SNMPG["SNMPv3 presentation"]
    POLL["Monitoring polls"]
    AG6["Node and BMC agents"]
    POLL -->|"authPriv, SHA authentication, AES privacy"| AG6
  end
  subgraph KEYG["cephx key formats"]
    K256["aes256k key, Tentacle default"]
    KAES["legacy aes key, two CSI node keys only"]
    KERN["Kernel client, before Linux 7.0"]
    K256 -->|"rejected, EINVAL"| KERN
    KAES -->|"accepted"| KERN
  end
  subgraph ENCG["Encodings on the APIs"]
    YML["YAML manifests, K8s and Rook"]
    REST["JSON over REST, RESTCONF and RGW admin"]
    S3E["S3, HTTP with XML bodies"]
  WIRE ~~~ POLL
  AG6 ~~~ K256
  KERN ~~~ YML
  end
```

## Layer 7 — Application

What an operator or a workload actually touches. The netboot trio
installs and inventories new nodes; K3s schedules everything,
including the Rook operator, which in turn operates Ceph's three
modes at once on the same OSDs. The voice TTS pair is the standing
example tenant: stateless, scheduled anywhere, reachable through its
NodePort. Around the platform sit the operations applications —
monitoring that polls everything over SNMPv3, and the credential
vault that every secret in this design passes through, record-first.

```mermaid
flowchart TD
  subgraph BOOT["Install services"]
    DNSM["dnsmasq, DHCP and TFTP"]
    NGX["nginx, boot and payload tree over HTTP"]
    INV["Inventory listener, install reports"]
  end
  subgraph PLAT["Platform"]
    K3S["K3s, scheduling and service discovery"]
    ROOK["Rook operator"]
    ETCD7["etcd, cluster state"]
  end
  subgraph STORE["Ceph, three modes at once"]
    RBD["Block, ceph-block volumes"]
    CFS["File, ceph-filesystem shared folders"]
    RGW7["Object, S3 via RGW gateways"]
  end
  subgraph TENANT["Tenant workloads"]
    TTS["Voice TTS pair, the example tenant"]
    APP7["Future workloads"]
  end
  subgraph OPS["Operations"]
    MON7["Monitoring, SNMP poller and alerting"]
    VAULT["Credential vault"]
  end
  K3S -->|"runs"| ROOK
  K3S --- ETCD7
  ROOK -->|"operates"| RBD
  ROOK -->|"operates"| CFS
  ROOK -->|"operates"| RGW7
  K3S -->|"schedules"| TTS
  K3S -->|"schedules"| APP7
  APP7 -->|"block volumes"| RBD
  APP7 -->|"shared folders"| CFS
  APP7 -->|"buckets"| RGW7
  INV ~~~ K3S
  ETCD7 ~~~ RBD
  RGW7 ~~~ TTS
  APP7 ~~~ MON7
```
