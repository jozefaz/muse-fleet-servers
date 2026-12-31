# Deploy a workload

Every workload on this cluster uses this recipe. The recipe comes
from the first real tenant. That tenant is a voice synthesis service
with two parts. A front door takes requests. An engine behind the
front door does the work. The shape is the template: one namespace,
deployments, one internal service, and one NodePort. The names in
this document are examples.

## Prerequisites

1. **Admin access.** You need a kubeconfig for the cluster on the
   management workstation. The version of `kubectl` must match the
   version of the cluster. The firewall permits only that one source
   to the API port (see [networking.md](networking.md)). If
   `kubectl` cannot reach the API, the cause is the firewall. The
   cause is not a cluster fault.
2. **Node health first.** Do a check of node health before you
   change any object. The command `kubectl get nodes` must show
   every node as `Ready`. A deployment on a cluster with a sick node
   gives no useful information about the workload.
3. **Images present on every node.** This cluster has no registry.
   Operators build or pull images on a reference host. Operators
   export the images to a tar. Operators import the tar into the
   containerd of *each* node:

  ```sh
  # on the reference host
  docker save myimage:latest | sha256sum   # record the hash
  # ferry the tar to each node, verify the hash matches there, then:
  sudo k3s ctr images import myimage.tar
  sudo k3s ctr images ls | grep myimage    # same image ID everywhere
  ```

   The SHA-256 of the tar must be the same at every hop. The
   imported image ID must be the same on all nodes. A pull on the
   build host does not prove that a node can use the image. Manifests
   in this repository use `imagePullPolicy: Never` because operators
   import the images first. With a real registry, pull the image and
   use `IfNotPresent`. Before you apply a manifest, prove that the
   image exists on every node where the pod can start.

## The worked pattern

Use one namespace for each workload family. The voice service uses
two deployments. Parts outside the cluster talk only to the front
door. The engine gets requests only from inside the cluster.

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

The front door reaches the engine at a URL. Inside the cluster, the
front door uses the DNS name of the service in that URL. The pair
used the same URL shape when the two parts ran as two containers on
one host. The move to the cluster changed the resolution of the
name. The move did not change the shape of the configuration.

## Choosing storage

Select the storage for each volume in this order:

- **Stateless → `emptyDir`** (or no volume at all). The voice pair
  stores no data. The images contain the models and the voices of
  the pair. Both deployments use `emptyDir` for scratch space. If a
  restart loses no data, do not give the workload storage.
- **Single-pod state → `ceph-block`.** This class gives a
  ReadWriteOnce RBD volume. The volume attaches to one pod at a
  time. The volume lets a stateful pod survive the loss of its node.
  Drain the node, and the pod moves to another node. The pod
  attaches the same volume again on the new node. (See the drain
  test in [ceph.md](ceph.md).)
- **Shared state → `ceph-filesystem`.** CephFS gives ReadWriteMany
  access. Several pods can mount the same folder at the same time.
  Use this class when more than one writer needs the same files. Do
  not use it as the default. With a shared filesystem, the operator
  must manage concurrency.
- **Scratch → `local-path`.** This class is the default class. The
  volume lives on the OS disk of its node. The volumes are fast. The
  volume pins the pod to that node. Use this class for caches and
  for data that you can delete. Do not use this class for data that
  must pass a drain test.

## Exposing it

- **ClusterIP** is the default type. Only workloads inside the
  cluster can reach a ClusterIP service. They reach the service by
  DNS name (`voice-engine.voice`, or `voice-engine` from the same
  namespace). Backends and databases stay on ClusterIP. A service
  stays on ClusterIP if only other workloads call that service.
- **NodePort** gives the service a fixed high port on the address of
  every node. The voice front door uses a NodePort. Its consumer
  lives outside the cluster. The consumer uses the address of any
  node and port 30802. The cluster sends the request to the pod. The
  pod can run on any node. That any-node property is the purpose of
  the NodePort. The configuration of the consumer names the cluster.
  It does not name a host. The pod can move. The consumer does not
  need a change.

## Verification — per stage, not at the end

Verify each stage when you deploy that stage. Do not wait until the
end.

1. **Images:** `crictl images` (or `k3s ctr images ls`) on *every*
   node shows the image, with the same ID.
2. **Pods:** Run `kubectl -n voice get pods -o wide`. The pods must
   show `Running` on the node that you expect. With one replica and
   no constraints, record the node name that the command shows. Do
   not make an assumption about the placement.
3. **Internal path:** From the front pod, call the backend by its
   service name. The front pod must get a response. The log of the
   backend must show the front pod as the caller.
4. **External path:** Call the NodePort at the address of a node
   from outside the cluster. Use a node that does not run the pod.
5. **End to end:** Make the real consumer send a real request
   through the new path. Make sure that the response is the real
   result. In this example, the result is a valid audio file from
   the expected engine. The log of the serving pod must show the
   request. Then stop the workload on purpose: scale the workload to
   zero. The consumer must change to its next configured source.
   Scale the workload back. The consumer must use the workload again
   without help.

For stateful workloads, the acceptance proof is the **drain test**
in [ceph.md](ceph.md). That test writes a payload and records the
checksum. The test drains the node. The data of the pod on the new
node must be identical, byte for byte.

## Rollback

- **Manifests are the source of truth.** Keep the previous version
  of each manifest. For a rollback, use `kubectl apply` with the
  version that worked. Manifests make all cluster state. Do not edit
  that state by hand.
- **Consumer changes need a backup.** Before you point an outside
  consumer at the cluster, copy its current configuration to a
  backup file. Put the dated backup next to the live configuration.
  Change as few lines as possible. In this example, the change is
  only the endpoint and the failover chain. After the change, read
  the live configuration again.
- **Keep the old path in operation until the new path passes its
  tests.** The original containers of the voice pair stayed in
  operation through the full end-to-end proof. No workload used them.
  Those containers were the rollback tier. Their removal was a
  separate step at a later time. After that removal, a rollback must
  restore the backup configuration. Before that removal, a rollback
  can use the old path. That path is still in operation. Know which
  rollback method applies before you start.
