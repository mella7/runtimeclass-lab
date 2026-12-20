# Findings

Notes from running the lab, with the output trimmed to what matters.

**Setup (Dec 2026):** kind `kindest/node:v1.37.0`, containerd 2.3.4, gVisor `release-20261214.0`, urunc from `main` via `urunc-deploy`, QEMU + KVM, on an 8 GB laptop.

## 1. kind still ships a version 2 containerd config

containerd is 2.3.4, but `/etc/containerd/config.toml` says `version = 2`. containerd migrates it in memory on every start and says so:

```
level=warning msg="Configuration migrated from version 2, use `containerd config migrate` to avoid migration"
```

That's why `10-install-gvisor.sh` checks the version before choosing where to add the runtime. If you copy a v3 snippet into a v2 file, containerd won't find it.

## 2. The default handler is empty, not "runc"

```
NAME          RUNTIME
demo-urunc    urunc
demo-gvisor   runsc
demo-runc     (default)
```

The kubelet sends an empty `runtime_handler` when `runtimeClassName` is not set. containerd then uses `default_runtime_name` itself.

## 3. One shim per Pod, and you can tell the runtime from the shim name

13 Pods on the node, 13 shims. The three demo Pods:

```
containerd-shim-runc-v2  -id c7e666d088b0...   demo-runc
containerd-shim-runsc-v1 -id 3038c5556bbf...   demo-gvisor
containerd-shim-urunc-v2 -id 0fd537fce4b9...   demo-urunc
```

## 4. What actually runs under each shim

runc: `pause` and nginx, as plain host processes.

gVisor: no nginx anywhere on the host. Only `runsc-sandbox` (the Sentry), two `runsc-gofer` (one per container) and `runsc wait` helpers.

urunc: `pause` as a plain process, and nginx as a QEMU process booting a Unikraft kernel:

```
/opt/urunc/bin/qemu-system-x86_64 -m 268M -cpu host -enable-kvm ...
  -kernel /cntrRootfs/unikernel/app-nginx_kvm-x86_64 -initrd /cntrRootfs/unikernel/initrd
```

## 5. The overhead shows up in the sandbox size

demo-gvisor has a 32Mi limit and the RuntimeClass adds 64Mi of overhead. runsc was started with:

```
--total-memory 100663296
```

That's 96 MiB, the limit plus the overhead. `experiments/03-overhead-in-cgroups.sh` shows the same thing in the Pod cgroup.

## 6. The policy works, and the error is clear

```
Error from server (Forbidden): pods "plain" is forbidden: ValidatingAdmissionPolicy
'require-sandboxed-runtime' with binding 'require-sandboxed-runtime' denied request:
Pods in this namespace must set runtimeClassName to sandboxed or urunc
```

## 7. "Ready" is the wrong finish line for timing

First run, median time from `kubectl apply` to `Ready`, 5 runs each:

| runtime | Ready (s) |
| --- | --- |
| runc | 0.720 |
| gVisor | 0.746 |
| urunc | 0.680 |

urunc "winning" was the clue. Ready only means a process started, and for urunc that process is QEMU, not a booted nginx. All three numbers are mostly Kubernetes' own loop. The bench now also measures until nginx answers HTTP, which is what a user would notice. Numbers for that: _next run_.
