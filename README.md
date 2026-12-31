# muse-fleet-servers

**What:** A four-node home-lab server fleet — Lenovo ThinkAgile HX1321 1U nodes
running Debian 13, a K3s Kubernetes cluster, and a Rook-Ceph storage cluster —
installed, configured, and operated almost entirely over the network by a
purpose-built netboot service.

**Who:** A single-operator home lab. Written up so the design, the runbooks,
and the hard-won rules can be reused by anyone building the same thing.

**When:** Designed and built in December 2026.

**Where:** A home lab, on a dedicated server VLAN with a separate management
LAN for the BMCs. (All addresses in this repo are examples, not the real
ones.)

**Why:** Four identical small servers are more useful as one fleet — shared
storage, workloads that survive a node going down, and a bring-in process
repeatable enough that node four is indistinguishable from node one.

**How:**

- [Hardware](docs/hardware.md) — the nodes, the locked power-profile
  standard, and why BIOS "Custom Mode" matters on this firmware.
- [Bring-in runbook](docs/bring-in-runbook.md) — BMC-first, in order.
- [Claiming the servers as gadgets](docs/gadget-claiming.md) — how each
  node was paired into Muse, what a claim hands over, and the
  failure modes.
- [Networking](docs/networking.md) — the switch/firewall pattern and a
  step-by-step replication playbook, each step with its verification.
- [OSI model](docs/osi-model.md) — the whole setup drawn layer by
  layer, physical to application, as Mermaid diagrams.
- [Netboot](docs/netboot.md) — the `muse-netboot` service: design, and the
  rules that keep PXE installs from going wrong.
- [Kubernetes](docs/kubernetes.md) — the K3s layout.
- [Deploy a workload](docs/deploy-a-workload.md) — the recipe: images
  on every node, storage choices, ClusterIP vs. NodePort, and
  verification per stage.
- [Ceph](docs/ceph.md) — Rook-Ceph on eight raw SSDs, all three storage
  modes, and the drain test that proves it.
- [Ceph key types vs. the kernel client](docs/ceph-kernel-key-types.md) —
  Tentacle's aes256k cephx keys fail on kernels before 7.0; the scoped
  workaround.
- [Operating principles](docs/operating-principles.md) — the lessons the
  incidents taught, stated as rules.

Source included: the [`container/`](container/) directory is the complete
`muse-netboot` image source, and [`ceph/`](ceph/) holds the Rook manifests
as deployed (names and addresses genericized).

## License

Creative Commons Attribution-NonCommercial 4.0 International (CC BY-NC 4.0) —
see [LICENSE](LICENSE).
