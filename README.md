# muse-fleet-servers

**What:** A server fleet with four nodes in a home lab. The nodes are
Lenovo ThinkAgile HX1321 1U units with Debian 13. The fleet operates a
K3s Kubernetes cluster and a Rook-Ceph storage cluster. A purpose-built
netboot service installs each node over the network and sets its
configuration. The operator operates the fleet almost entirely over
the network.

**Who:** A single-operator home lab. This repository gives the design,
the runbooks, and the rules. Any person can use them to build the same
fleet.

**When:** The author designed and built the fleet in December 2026.

**Where:** A home lab. The nodes sit on a dedicated server VLAN. The
BMCs sit on a separate management LAN. (All addresses in this
repository are examples, not real addresses.)

**Why:** Four identical small servers give more value as one fleet.
The fleet has shared storage. Workloads continue when one node stops.
The bring-in procedure is repeatable. Node four has the same
configuration as node one.

**How:**

- [Hardware](docs/hardware.md): the nodes, the locked power-profile
  standard, and the reason that BIOS "Custom Mode" matters on this
  firmware.
- [Bring-in runbook](docs/bring-in-runbook.md): BMC-first, in order.
- [Claiming the servers as gadgets](docs/gadget-claiming.md): the
  claim procedure for each node, the access that a claim gives, and
  the failure modes.
- [Networking](docs/networking.md): the switch and firewall pattern
  and a step-by-step replication procedure. Each step has a check.
- [OSI model](docs/osi-model.md): the full setup in Mermaid diagrams,
  one diagram for each layer from physical to application.
- [Netboot](docs/netboot.md): the `muse-netboot` service, its design,
  and the rules that prevent PXE install errors.
- [Kubernetes](docs/kubernetes.md): the K3s layout.
- [Deploy a workload](docs/deploy-a-workload.md): the procedure:
  images on every node, storage choices, ClusterIP compared with
  NodePort, and a check for each stage.
- [Ceph](docs/ceph.md): Rook-Ceph on eight raw SSDs, all three
  storage modes, and the drain test for all three modes.
- [Ceph key types vs. the kernel client](docs/ceph-kernel-key-types.md):
  Tentacle's aes256k cephx keys fail on kernels before 7.0. The text
  gives the scoped workaround for the failure.
- [Operating principles](docs/operating-principles.md): the lessons
  from the incidents, in the form of rules.

The [`container/`](container/) directory has the complete
`muse-netboot` image source. The [`ceph/`](ceph/) directory has the
Rook manifests in the deployed form. The manifests use generic names
and generic addresses.

## License

Creative Commons Attribution-NonCommercial-NoDerivatives 4.0 International
(CC BY-NC-ND 4.0). See [LICENSE](LICENSE).
