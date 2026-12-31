# The fleet in OSI layers

This document shows the same setup as the other guides. The document has seven diagrams, one diagram for each OSI layer. The physical layer is at the bottom. The application layer is at the top. Each diagram uses Mermaid. GitHub renders each diagram in place. The addressing follows the documentation scheme in [networking.md](networking.md). All values are example values. A site replaces each placeholder with its own value.

## Layer 1 — Physical

The layer has four 1U nodes, one switch, and one firewall. Each node has three cables. Two cables are 10G direct-attach links for data. One cable is a 1G copper drop for the BMC of the node. Each node has two power supplies. A failure of one feed or one supply has no effect on operation.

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

The two 10G links form one LACP port-channel on the switch. The two links also form one 802.3ad bond on the host. An operator sets the trunk shape on the member ports before the operator adds the ports to the channel. The trunk shape is: native VLAN = server VLAN, and allowed VLAN = that VLAN only. The BMC stays a plain access port with portfast. The no-standalone-disable setting of the bundle lets a single leg send traffic without the other leg. A node in firmware can PXE-boot in this mode. At that time, the OS bond of the node does not exist, and the node cannot negotiate LACP.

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

The nodes use static addresses on the server VLAN. The BMCs are on the separate management LAN. The netboot service is the only DHCP server on the VLAN. The service has a pool and per-MAC pins. All traffic to other segments goes through the gateway. The gateway has only the named permits with least privilege from [networking.md](networking.md). The pod network and the service network of the cluster use the same fabric. Ceph replication traffic and heartbeat traffic use the same bonds. The design has no second storage network.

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

This layer shows the ports that carry the traffic of the fleet. The first group is cluster control: the API, etcd, and kubelet. The second group is the messenger traffic of Ceph, with the MON range and the OSD range, and the HTTP endpoint of RGW. The third group is the management plane: SSH for diagnostics, NETCONF for the configuration of switches, and SNMPv3 polling. The fourth group is the house services. All other groups use the house services. The NodePort of the voice service is the example of a tenant exposure. Any node answers on that NodePort.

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

Operators open sessions only for a specific task. Ambient sessions do not exist. An operator opens an SSH session or a NETCONF session for one switch change. The operator closes the session with an explicit logout. A session that ends without a logout stays on a VTY line of the switch. Many dead sessions block new sessions. NETCONF has a strict sequence for the handshake: wait for the hello message from the server, then lock, edit, validate, and commit.

Ceph clients hold messenger sessions to the MONs and the OSDs. Cephx authentication protects these sessions. The clients open the sessions again after a failure. API access uses a TLS session. The session carries the kubeconfig identity of the operator. The gadget agent of each node pairs one time. The operator opens a short claim window on the node. The agent pairs in that window. After the claim, the paired session stays active.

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

This layer covers encryption and encoding. The layer also contains the one permanent workaround of the fleet. TLS covers the API, the management planes, and the vault. The certificates come from the internal CA. SNMPv3 uses authPriv, with SHA authentication and AES privacy. The BMC agents accept SNMPv3 only, so the design uses SNMPv3 for all polls.

The cephx keys of Ceph are the sharp edge of this layer. Tentacle makes aes256k keys. Kernel clients before Linux 7.0 cannot read the aes256k format. For that reason, exactly two CSI node keys for kernel clients use the legacy aes format. The other keys use the aes256k format. The full story is in [ceph-kernel-key-types.md](ceph-kernel-key-types.md). The APIs use three encodings. The manifests use YAML. The switch tools and the cluster tools use JSON over REST. S3 at the object gateway uses HTTP with XML.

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

This layer shows the applications that an operator or a workload uses. The netboot trio installs new nodes and records the inventory of new nodes. K3s schedules all workloads. K3s also schedules the Rook operator. The Rook operator operates the three modes of Ceph at the same time, on the same OSDs.

The voice TTS pair is the example of a tenant in this design. The pair has no state. K3s can schedule the pair on any node. Clients reach the pair through its NodePort. Two operations applications sit beside the platform. The monitoring application polls all devices over SNMPv3. The credential vault holds all secrets of this design. An operator records each secret in the vault before the operator uses the secret.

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
