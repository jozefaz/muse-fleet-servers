# Deploy a workload

The recipe every workload on this cluster follows, generalized from
the first real tenant: a two-part voice synthesis service (a front
door that takes requests, and an engine behind it that does the
work). The shape — namespace, deployments, one internal service, one
NodePort — is the template; the names below are examples.

## Prerequisites

- **Admin access.** A kubeconfig for the cluster on the management
  workstation, with a `kubectl` whose version matches the cluster.
  The firewall permits exactly that one source to the API port
  (see [networking.md](networking.md)) — if `kubectl` can't reach
  the API, that's a firewall fact, not a cluster fault.
- **Node health first.** `kubectl get nodes` — every node `Ready`
  before you change anything. Deploying onto a sick cluster teaches
  you nothing about your workload.
- **Images present on every node.** This cluster has no registry.
  Images are built or pulled on a reference host, exported to a tar,
  and imported into *each* node's containerd:

  ```sh
  # on the reference host
  docker save myimage:latest | sha256sum   # record the hash
  # ferry the tar to each node, verify the hash matches there, then:
  sudo k3s ctr images import myimage.tar
  sudo k3s ctr images ls | grep myimage    # same image ID everywhere
  ```

  The tar's SHA-256 must match at every hop, and the imported image
  ID must be identical on all nodes — "it pulled on the build host"
  is not evidence any node can run it. Because images are
  pre-imported, manifests here use `imagePullPolicy: Never`. (With a
  real registry you'd pull instead and use `IfNotPresent`; the
  discipline is the same — prove the image exists where the pod can
  land *before* you apply.)

## The worked pattern

One namespace per workload family. The voice service runs two
deployments: the front door is the only part anything outside the
cluster talks to; the engine is reachable only from inside.

```yaml
apiVersion: v1
kind: Namespace
metadata:
  name: voice
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: voice-engine
  namespace: voice
spec:
  replicas: 1
  selector:
    matchLabels: { app: voice-engine }
  template:
    metadata:
      labels: { app: voice-engine }
    spec:
      containers:
        - name: engine
          image: voice-engine:latest
          imagePullPolicy: Never
          ports: [{ containerPort: 8000 }]
          volumeMounts:
            - { name: scratch, mountPath: /app/data }
      volumes:
        - name: scratch
          emptyDir: {}
---
apiVersion: v1
kind: Service
metadata:
  name: voice-engine
  namespace: voice
spec:
  selector: { app: voice-engine }
  ports: [{ port: 8000, targetPort: 8000 }]   # ClusterIP: in-cluster only
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: voice-front
  namespace: voice
spec:
  replicas: 1
  selector:
    matchLabels: { app: voice-front }
  template:
    metadata:
      labels: { app: voice-front }
    spec:
      containers:
        - name: front
          image: voice-front:latest
          imagePullPolicy: Never
          ports: [{ containerPort: 8002 }]
          env:
            - { name: PORT, value: "8002" }
            - name: ENGINE_URL
              value: "http://voice-engine:8000/v1/audio/speech"
---
apiVersion: v1
kind: Service
metadata:
  name: voice-front
  namespace: voice
spec:
  type: NodePort
  selector: { app: voice-front }
  ports:
    - { port: 8002, targetPort: 8002, nodePort: 30802 }
```

Note the engine's URL: inside the cluster the front door reaches it
by service DNS name, in exactly the URL shape the same pair used
when it ran as two plain containers on one host. Moving into the
cluster changed *where* the name resolves, not the configuration's
shape.

## Choosing storage

Decide per volume, in this order:

- **Stateless → `emptyDir`** (or no volume at all). The voice pair
  stores nothing: its models and voices are baked into the images,
  so both deployments run on `emptyDir` scratch. If a restart loses
  nothing, don't give it storage to lose.
- **Single-pod state → `ceph-block`.** A ReadWriteOnce RBD volume.
  It attaches to one pod at a time, and it is what lets a stateful
  pod survive its node: drain the node and the pod reschedules
  elsewhere and reattaches the *same* volume (see the drain test in
  [ceph.md](ceph.md)).
- **Shared state → `ceph-filesystem`.** CephFS, ReadWriteMany: the
  same folder mounted by several pods at once. Reach for it when
  more than one writer genuinely needs the same files, not by
  default — shared filesystems make concurrency your problem.
- **Scratch → `local-path`.** The default class. Node-local (it now
  lives on the node's OS disk), fast, and *pinned*: a pod with a
  local-path volume can only run where the volume already is.
  Fine for caches and throwaway data; never for anything you'd
  drain-test.

## Exposing it

- **ClusterIP** (the default) is reachable only from inside the
  cluster, by DNS name (`voice-engine.voice`, or just `voice-engine`
  from the same namespace). Backends, databases, and anything only
  other workloads call stay ClusterIP.
- **NodePort** publishes the service on a fixed high port on
  *every* node's address. The voice front door is a NodePort because
  its consumer lives outside the cluster: the consumer points at
  any node's address on port 30802 and the cluster routes it to the
  pod, wherever it currently runs. That any-node property is the
  point — the consumer's configuration names the *cluster*, not a
  host, so the pod can move without the consumer changing.

## Verification — per stage, not at the end

A stage is done when it has been exercised, in the order deployed:

1. **Images:** `crictl images` (or `k3s ctr images ls`) on *every*
   node shows the image, with the same ID.
2. **Pods:** `kubectl -n voice get pods -o wide` — Running, on the
   node you expected (with one replica and no constraints, note
   where it landed; placement is a fact to record, not assume).
3. **Internal path:** from the front pod, call the backend by its
   service name and confirm the request arrives (response *and* the
   backend's log line showing the front pod as the caller).
4. **External path:** call the NodePort on a node's address from
   outside the cluster — including a node the pod is *not* on.
5. **End to end:** the real consumer makes a real request through
   the new path, and the response is verified as the real thing
   (here: a valid audio file from the expected engine, confirmed in
   the serving pod's log). Then break it on purpose: scale the
   workload to zero and watch the consumer fail over to its next
   configured source, scale back, and watch it resume on its own.

For anything stateful, the acceptance proof is the **drain test**
in [ceph.md](ceph.md): payload written, checksum recorded, node
drained, pod verified byte-identical on its new node.

## Rollback

- **Manifests are the source of truth.** Keep the previous version
  of the manifest; rollback is `kubectl apply` of the version that
  worked. There is no cluster state worth hand-editing that a
  manifest didn't put there.
- **Repointing a consumer is a config change with a backup.**
  Before pointing an outside consumer at the cluster, copy its
  current configuration aside (dated backup next to the live one),
  change as few lines as possible — here, exactly the endpoint and
  the failover chain — and read the live config back after.
- **Keep the old path alive until the new one is proven.** The
  voice pair's original containers kept running, unreferenced,
  through the whole end-to-end proof; they were the rollback tier.
  Decommissioning them was a separate, later step — and only after
  it does rollback become "restore the backup config" instead of
  "the old path is still warm." Know which side of that line
  you're on.
