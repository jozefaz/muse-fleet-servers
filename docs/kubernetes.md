# Kubernetes — K3s layout

- **K3s v1.37.4**. The embedded-etcd control plane operates in HA mode
  on nodes 1–3. Node 4 joined later as an agent. The control plane
  stays at three for etcd quorum. Node 4 is an equal workload node.
  Node 4 is not a fourth control-plane member.
- The operator added node 4 *after* workloads already operated in the
  cluster. Node 4 joined cleanly. The late addition was deliberate. A
  node that joins in this way is no different from the original three
  nodes. The node is not special forever because it came later.
- Only the management workstation can reach the Kubernetes API. A
  firewall policy permits that one source to the API port on the node
  addresses. The server segment has no general route to the API.
- Storage: the built-in `local-path` provisioner remains the default
  class. The provisioner now writes to the OS disk, because the data
  disks belong to Ceph. The operator treats the default class as
  scratch. Workloads that matter use the Ceph classes. See
  [ceph.md](ceph.md).

## Proof standard for cluster changes

A cluster change is complete only after the operator *exercises* the
change. A clean apply of the manifests alone does not complete the
change:

- Cluster DNS resolves from a pod.
- A multi-replica test workload serves through a NodePort from more
  than one node.
- A test PVC binds. The operator writes data to the PVC and reads the
  data back. The operator then deletes the PVC without errors.
- For storage work, the drain test in [ceph.md](ceph.md) passes.

The operator removes a test workload after the workload proves its
purpose.
