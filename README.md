# runtimeclass-lab

Companion lab for the post **"runtimeClassName is just a string"**. Every command and config from the post, on a one-node kind cluster, so you can see each layer yourself instead of taking my word for it.

What you get:

- a kind cluster with containerd
- gVisor installed by hand, the way the post describes it (shim in `PATH`, an entry in containerd's runtimes table, a node label, a RuntimeClass)
- urunc installed with its own `urunc-deploy` DaemonSet, for comparison
- a script that prints the handler, the shims and the process trees for each runtime
- a ValidatingAdmissionPolicy that forces sandboxed runtimes in one namespace
- a startup timing script that writes a CSV

## Requirements

- Linux x86_64 (gVisor and urunc are Linux-only)
- Docker, [kind](https://kind.sigs.k8s.io/), kubectl, curl, bzip2
- `/dev/kvm` for urunc. Without KVM everything except urunc still works
- About 4 GB of free RAM. Scripts run one thing at a time

## Run it

```bash
./scripts/00-create-cluster.sh     # kind cluster, prints the containerd version
./scripts/10-install-gvisor.sh     # node side by hand + RuntimeClass "sandboxed"
./scripts/20-install-urunc.sh      # optional, needs /dev/kvm
./scripts/30-inspect.sh            # handlers, shims, process trees, overhead
./scripts/35-policy-demo.sh        # enforcement: unsandboxed Pod refused
./scripts/40-startup-bench.sh      # timing, writes results/startup.csv
./scripts/99-cleanup.sh            # delete the cluster
```

`10-install-gvisor.sh` is worth reading before you run it. It's the whole "node side" of the post in about 20 lines: it detects whether containerd uses config version 2 or 3, appends the `runsc` runtime under the right table, restarts containerd and labels the node.

## Layout

```
kind/cluster.yaml                       one node, /dev/kvm mounted
manifests/runtimeclass-gvisor.yaml      RuntimeClass "sandboxed" -> handler runsc
manifests/pods/                         one demo Pod per runtime
manifests/policy/                       ValidatingAdmissionPolicy + namespace
scripts/                                numbered, run in order
```

## Notes on the timing numbers

- Two numbers per run, both from `kubectl apply`: until the Pod is `Ready`, and until nginx answers HTTP. Only the second one tells runtimes apart: `Ready` just means a process started, which for urunc is QEMU, not the booted unikernel.
- One Pod at a time, after a warm-up run with images already pulled.
- urunc boots a unikernel build of nginx, runc and gVisor run `nginx:alpine`. Same app, not the same image.
- kind adds its own overhead. Compare the runtimes with each other, not with numbers from other setups.

## Versions

Tested in December 2026 with:

- kind node image `kindest/node:v1.37.0` (Kubernetes 1.37.0)
- containerd 2.3.4 (the node's config file is still `version = 2`, containerd migrates it at startup)
- gVisor `release-20261214.0`
- urunc from `main`, installed with `urunc-deploy`, QEMU + KVM

## License

MIT
