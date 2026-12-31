# Kubernetes — K3s layout

- **K3s v1.37.4**, embedded-etcd HA control plane on nodes 1–3; node 4
  joined later as an agent. The control plane stays at three for etcd
  quorum; node 4 is an equal workload node, not a fourth control-plane
  member.
- Node 4 was stood up *after* workloads were already running in the
  cluster and joined clean, deliberately: a node added this way ends
  up no different from the original three, instead of being special
  forever because it was "the one that came later."
- The Kubernetes API is reachable from the management workstation only
  — a firewall policy permits exactly that source to the API port on
  the node addresses; the server segment has no general route to it.
- Storage: the built-in `local-path` provisioner remains the default
  class (it now writes to the OS disk, since the data disks belong to
  Ceph) and is treated as scratch. Anything that matters uses the Ceph
  classes — see [ceph.md](ceph.md).

## Proof standard for cluster changes

A cluster change is done when it has been *exercised*, not when the
manifests applied cleanly:

- Cluster DNS resolves from a pod.
- A multi-replica test workload serves through a NodePort from more
  than one node.
- A test PVC binds, is written to, is read back, and deletes cleanly.
- For storage work, the drain test in [ceph.md](ceph.md) passes.

Test workloads are removed after they prove the thing they were for.
