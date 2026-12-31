# Ceph — the fleet's storage layer

**Rook v1.21.5 operates Ceph v20.2.4 (Tentacle)** on eight data SSDs.
The SSDs are raw devices in the four nodes. The manifests are in
[`../ceph/`](../ceph/).

## Why raw disks

The nodes first used per-node ZFS mirror pools for workspace storage.
The first Ceph design kept those pools. That design used ZFS volumes
for the OSDs. Two storage systems in one stack cause a problem. The
redundancy of the lower system works against the placement logic of
the upper system. Ceph must get raw block devices. This design gives
Ceph raw block devices.

Operators moved all data off the pools. One payload was not
recreatable, and operators copied that payload to a different
location. Operators did a check of the SHA-256 at the source, in
transit, and at the destination. All other data on the pools was
recreatable scratch. Operators then destroyed the pools, one node at
a time. Operators gave the free SSDs to Rook.

All eight drives passed a SMART gate before the change. The health
result was PASSED for every drive. The wear indicator showed 100 for
every drive. Every drive had zero reallocations.

The failure model changed. A ZFS mirror survives the failure of one
disk. Host-level Ceph replication survives the failure of one server.

## Layout

- Three **MONs** run on the three control-plane nodes. Placement pins
  the MONs to those nodes.
- The **MGR** pair runs on the same three nodes. One MGR is active.
  One MGR is on standby.
- **8 OSDs** run on the two raw SSDs in each node. The device class
  is `ssd`. The failure domain is the host.
- All pools have replication **size 3 / min_size 2**.
- **Device names are set for each node in the cluster spec.** The
  names are not the same on all nodes. On one node, the M.2 OS device
  is between the two SSDs in the device list. The SSDs of that node
  are not the first two letters. Do not use a pattern to find device
  names on other nodes. List the devices on each node. Write down
  the names that you find.

## All three modes

- **Block:** the RBD pool and StorageClass `ceph-block` give RWO
  volumes.
- **File:** CephFS has one active MDS and one MDS on hot standby.
  StorageClass `ceph-filesystem` gives RWX shared folders.
- **Object:** the RGW object store has two gateways. The
  StorageClass is `ceph-bucket`. The S3 endpoint is available only
  inside the cluster.

The three modes use the same OSDs. The modes use space only for the
data that they store. The replication factor is the only multiplier.
The replication factor applies to each byte. It does not apply to
each mode.

## Capacity math

8 × 447 GiB = **3.5 TiB raw**. At replication size 3, a pool has
approximately **1.1 TiB** of usable space. Plan for approximately
1 TiB. Ceph needs space below the full ratios. A cluster at 90% full
needs constant attention from the operator.

Four hosts have clear limits. If the cluster loses one node, the
cluster is degraded but continues to serve data. If the cluster
loses a second node before the rebuild ends, some placement groups
fall below `min_size`. Those placement groups pause. They stay
paused until a host is available again. Four hosts is the minimum
for Ceph. Four hosts is not the best number. This design accepts
that limit.

## The drain test

A green dashboard does not prove that the storage works. The drain
test gives the proof. The test has these steps:

1. A stateful workload on a `ceph-block` volume writes a known
   payload. Record its SHA-256.
2. Drain the node with the `kubectl drain` command. The pod
   disruption budgets of Rook hold the drain until OSD removal is
   safe. Then the budgets release the drain. A slow drain shows that
   the safety system works.
3. The workload moves to another node. The workload attaches the
   **same** volume again. The payload checksum is the same as the
   recorded checksum.
4. Repeat the test in the other direction. Then remove the test
   workload. Make sure that the cluster shows all OSDs up and in.
   Make sure that all PGs are clean.

This test passed in both directions during the build. An RWX smoke
test on CephFS passed. The RGW test did a full round trip: create,
PUT, GET, and DELETE on a bucket.

## Standing warning

The cluster has a permanent `HEALTH_WARN`. Three advisories cause
this warning. All three advisories come from the key-type workaround
in [ceph-kernel-key-types.md](ceph-kernel-key-types.md). The
operators understand the warning. The design includes the warning on
purpose. The warning will go away when the nodes use a 7.0+ kernel.
An operator must be able to explain a warning line by line. A
warning that the operator cannot explain is a problem.
