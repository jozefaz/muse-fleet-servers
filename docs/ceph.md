# Ceph — the fleet's storage layer

**Rook v1.21.5 operating Ceph v20.2.4 (Tentacle)**, on the four nodes'
eight data SSDs as **raw devices**. Manifests as deployed are in
[`../ceph/`](../ceph/).

## Why raw disks (the road not taken)

The nodes originally carried per-node ZFS mirror pools as their
workspace storage. The first Ceph design kept those pools and backed
OSDs with ZFS volumes — two storage systems stacked, with the lower
one's redundancy fighting the upper one's placement logic. Ceph wants
raw block devices; the honest design gives it raw block devices.

So: the pools were evacuated (the one non-recreatable payload copied
off with SHA-256 verified at source, in transit, and at destination —
everything else on them was recreatable scratch), destroyed node by
node, and the freed SSDs handed to Rook. Before any of that, all eight
drives passed a SMART gate: health PASSED, wear indicator 100, zero
reallocations on every drive.

The per-node failure model changed for the better in the process: a
ZFS mirror survives a dead *disk*; host-level Ceph replication
survives a dead *server*.

## Layout

- **MONs ×3** on the control-plane trio (placement-pinned), **MGR**
  active + standby on the same trio.
- **8 OSDs** — the two raw SSDs in each node, device class `ssd`,
  host failure domain.
- All pools replicated **size 3 / min_size 2**.
- **Device names are pinned per node in the cluster spec.** They are
  not uniform: on one node the M.2 OS device enumerates *between* the
  two SSDs, so its SSDs are not the first two letters. Never
  pattern-match device names across nodes — enumerate each node and
  write down what is actually there.

## All three modes

- **Block** — RBD pool + StorageClass `ceph-block` (RWO volumes).
- **File** — CephFS (1 active MDS + hot standby) + StorageClass
  `ceph-filesystem` (RWX shared folders).
- **Object** — RGW object store, 2 gateways + StorageClass
  `ceph-bucket`; the S3 endpoint is in-cluster only.

The modes share the same OSDs and consume space only for data actually
stored; the only multiplier is the replication factor, and it applies
per byte, not per mode.

## Capacity math

8 × 447 GiB = **3.5 TiB raw → ~1.1 TiB usable per pool at size 3**.
Plan against ~1 TiB: Ceph wants headroom under its full ratios, and a
cluster you have to babysit at 90% is a chore, not a tool.

Honest limits of four hosts: lose one node and the cluster is degraded
but serving. Lose a second node before the rebuild finishes and some
placement groups fall below `min_size` and pause until a host returns.
Four hosts is Ceph's floor, not its sweet spot — this design accepts
that knowingly.

## The drain test — the standard of proof

Storage isn't done when the dashboard is green. It's done when:

1. A stateful workload on a `ceph-block` volume writes a known payload;
   record its SHA-256.
2. `kubectl drain` the node it landed on. Rook's pod disruption budgets
   hold the drain until OSD removal is safe, then release it — the
   drain taking its time *is* the safety system working.
3. The workload reschedules to another node, reattaches the **same**
   volume, and the payload checksum verifies identical.
4. Repeat in the other direction, then clean up the test workload and
   confirm the cluster returns to all OSDs up/in, all PGs clean.

This passed in both directions during the build, plus an RWX smoke
test on CephFS and a bucket create/PUT/GET/DELETE round-trip on RGW.

## Standing warning

The cluster carries a permanent `HEALTH_WARN` — three advisories, all
from the key-type workaround in
[ceph-kernel-key-types.md](ceph-kernel-key-types.md). Understood, by
design, and reversible when the nodes run a 7.0+ kernel. A warning you
can explain line by line is documentation; a warning you can't is a
problem.
