# Ceph Tentacle cephx key types vs. the Linux kernel client

**Symptom:** On a new Rook-Ceph cluster with Ceph 20.2 (Tentacle),
CSI provisioning works, but every mount from a node fails:

```text
failed to add secret to kernel: Invalid argument
```

The failure occurs for krbd (RBD) mounts and for kernel CephFS
mounts. Clients in userspace work without this failure. The CSI
provisioner and librbd are examples. The failure looks like a CSI
problem or a permissions problem, but the cause is different.

## Cause

Ceph 20.2 makes **aes256k** cephx keys by default. This is the
CVE-2025-30156 hardening. The keys have 60 characters. The Ceph
client in the kernel can parse aes256k keys only in **Linux 7.0**
and later versions. Debian 13 has kernel 6.12. When the CSI node
plugin gives the key to the kernel, the kernel rejects the key. The
mount then fails with `EINVAL`.

## Workaround (scoped, deliberate)

Change only the two CSI node keys for the kernel to the legacy
`aes` type. Update the CSI secrets that match those keys:

```bash
ceph auth rotate --key_type aes client.csi-rbd-node
ceph auth rotate --key_type aes client.csi-cephfs-node
```

The MON, OSD, and MGR keys stay at aes256k. The provisioner keys and
the admin keys also stay at aes256k. The change does not change the
key types of the other identities. The two changed identities have
low privileges. The two identities exist only inside the cluster.

## Cost

`ceph -s` shows standing `HEALTH_WARN` advisories. The two clients
have key types that Ceph rates as insecure. The MONs permit
authentication with insecure key types. The MONs also permit the
creation of insecure key types. The setting
`mon_auth_allow_insecure_key` is back at its default value `true`.
Accept these advisories. Record the reason for them. In this
repository, this file records the reason.

## Exit

When the nodes use a 7.0+ kernel, change the same two keys to
aes256k again. Restore the MON setting. The warnings will clear.

## Adjacent trap

The example CephFS StorageClass in Rook has `mountOptions: [debug]`.
Current kernels reject that option. In dmesg, the kernel shows the
message `ceph: Unknown parameter 'debug'`. The mount fails. Remove
the `debug` option.
