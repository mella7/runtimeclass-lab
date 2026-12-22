# runtimeclass-lab

A small kind lab for one question: what happens to `runtimeClassName: something` between `kubectl apply` and a running container?

It's the companion to my post *runtimeClassName is just a string*. The post explains it, this repo lets you check every claim on your own laptop, including the parts where things break.

## Quick start

```bash
make up            # kind cluster, gVisor by hand, urunc via urunc-deploy
make inspect       # handlers, shims, what runs under each shim
make experiments   # everything in experiments/
make bench         # startup timing, writes results/startup.csv
make down
```

`make help` lists the rest. Each step runs alone, one after the other, so it's fine on an 8 GB machine.

## Experiments

Each one is a single script that proves (or breaks) one thing from the post.

| script | what it shows |
| --- | --- |
| `01-wrong-handler.sh` | a RuntimeClass with a handler no node has is accepted by the API server and only fails at `RunPodSandbox` |
| `02-whose-kernel.sh` | `uname -r` and `dmesg` from runc vs gVisor, and the boot log of the urunc unikernel, which has no shell to ask |
| `03-overhead-in-cgroups.sh` | the RuntimeClass overhead lands in the Pod cgroup, not only in the scheduler's math |
| `04-restart-containerd.sh` | restart containerd, shims keep their PIDs, nginx keeps answering |
| `05-policy-trap.sh` | the sandbox policy checks the name, so swapping the handler behind it slips past (restores itself afterwards) |
| `06-crun-same-shim.sh` | a `crun` handler that reuses `containerd-shim-runc-v2`: same shim, different binary |

Most of them need `make inspect` to have run first, because they reuse the demo Pods.

## What I saw

The first run on my laptop is written up in [docs/findings.md](docs/findings.md): the version 2 config inside kind, the empty default handler, what each shim actually runs, and why timing to `Ready` lies about urunc.

## What's where

```
kind/cluster.yaml        one node, /dev/kvm mounted for urunc
manifests/               RuntimeClass, demo Pods, the policy
scripts/                 setup, inspect, policy demo, bench (numbered, in order)
experiments/             one claim per script
docs/findings.md         results from a real run
```

## Before you run it

- Every script talks to the `kind-rclab` context only, never to your current kubectl context. Some experiments delete RuntimeClasses and install admission policies, so that matters.
- gVisor and urunc are pulled at their latest versions by default. Pin them with `GVISOR_RELEASE=20261214` and `URUNC_REF=<tag>` if you want the same run twice.
- `06-crun-same-shim.sh` downloads a crun binary from its GitHub release without checking a signature. Read it first if that bothers you.

## Things that will bite you

- **The containerd config version.** kind ships containerd 2.x with a `version = 2` file. `10-install-gvisor.sh` reads the version and picks the right table; snippets from blog posts often don't.
- **No KVM, no urunc.** gVisor works without it. On a VM, you need nested virtualization.
- **No `pstree` in the kind node.** The scripts use `ps --ppid` instead.
- **`Ready` is not "serving".** See finding 7.

## Requirements

Linux on x86_64, Docker, kind, kubectl, curl, bzip2. `/dev/kvm` for urunc. Kubernetes 1.30 or newer for the policy (kind's default image is newer than that).

## Tested with

- kind node image `kindest/node:v1.37.0` (Kubernetes 1.37.0)
- containerd 2.3.4
- gVisor `release-20261214.0`
- urunc from `main`, QEMU + KVM

## License

MIT
