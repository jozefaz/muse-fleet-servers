# Ceph Tentacle cephx key types vs. the Linux kernel client

**Symptom:** on a fresh Rook-Ceph cluster running Ceph 20.2
(Tentacle), CSI provisioning works, but every node-side mount fails:

```text
failed to add secret to kernel: Invalid argument
```

— for krbd (RBD) and kernel CephFS mounts alike. Userspace clients
(the CSI provisioner, librbd) work fine, which makes the failure look
like a CSI or permissions problem. It isn't.

## Cause

Ceph 20.2 mints **aes256k** cephx keys by default (the CVE-2025-30156
hardening; 60-character keys). The in-kernel Ceph client only learned
to parse aes256k keys in **Linux 7.0**. On any older kernel — Debian
13 ships 6.12 — the kernel rejects the key when the CSI node plugin
hands it over, and the mount dies with `EINVAL`.

## Workaround (scoped, deliberate)

Rotate **only the two kernel-facing CSI node keys** to the legacy
`aes` type, and update the matching CSI secrets:

```bash
ceph auth rotate --key_type aes client.csi-rbd-node
ceph auth rotate --key_type aes client.csi-cephfs-node
```

Everything else — MONs, OSDs, MGR, provisioner and admin keys — stays
aes256k. The blast radius is two low-privilege, cluster-internal node
identities, not the cluster's key hygiene generally.

## Cost

`ceph -s` carries standing `HEALTH_WARN` advisories: the two clients
hold insecure key types, and the MONs allow authentication with (and
creation of) insecure key types (`mon_auth_allow_insecure_key` back at
its default `true`). Accept them knowingly, and write down *why* they
are there — in this repo, that's this file.

## Exit

When the nodes run a 7.0+ kernel, rotate the same two keys back to
aes256k, restore the MON setting, and the warnings clear.

## Adjacent trap

Rook's example CephFS StorageClass ships `mountOptions: [debug]`.
Current kernels reject it (`ceph: Unknown parameter 'debug'` in
dmesg) and the mount fails. Remove it.
