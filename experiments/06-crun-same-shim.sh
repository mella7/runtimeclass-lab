#!/usr/bin/env bash
# Claim: runtime_type picks the shim, BinaryName picks what the shim runs.
# Add a "crun" handler that reuses containerd-shim-runc-v2 with crun as the
# binary, then look at what actually started.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib.sh
need curl

# Latest release unless you pin one: CRUN_VERSION=1.x ./experiments/06-crun-same-shim.sh
if [ -z "${CRUN_VERSION:-}" ]; then
  release="$(curl -fsSL https://api.github.com/repos/containers/crun/releases/latest)"
  CRUN_VERSION="$(awk -F'"' '/"tag_name"/ {print $4; exit}' <<<"$release")"
fi
[ -n "$CRUN_VERSION" ] || die "could not find the latest crun release, set CRUN_VERSION"
ARCH="$(uname -m | sed 's/x86_64/amd64/; s/aarch64/arm64/')"
URL="https://github.com/containers/crun/releases/download/${CRUN_VERSION}/crun-${CRUN_VERSION}-linux-${ARCH}"

if ! node test -x /usr/local/bin/crun; then
  log "Installing crun ${CRUN_VERSION} into the node"
  tmp="$(mktemp)"
  curl -fsSL -o "$tmp" "$URL" || die "download failed, set CRUN_VERSION to a release that exists"
  chmod +x "$tmp"
  docker cp "$tmp" "$NODE:/usr/local/bin/crun"
  rm -f "$tmp"
fi
node crun --version | head -1

if ! node grep -q 'runtimes.crun\]' /etc/containerd/config.toml; then
  log "Adding the crun handler (same runtime_type as runc, different BinaryName)"
  if [ "$(node sh -c "grep -m1 '^version' /etc/containerd/config.toml | tr -dc 0-9")" = 3 ]; then
    base='plugins."io.containerd.cri.v1.runtime".containerd.runtimes.crun'
  else
    base='plugins."io.containerd.grpc.v1.cri".containerd.runtimes.crun'
  fi
  # Use the same cgroup driver setting the runc handler already has.
  sysd="$(node sh -c "containerd config dump 2>/dev/null | grep -m1 -o 'SystemdCgroup = [a-z]*' | awk '{print \$3}'")"
  node sh -c "printf '\n[%s]\n  runtime_type = \"io.containerd.runc.v2\"\n[%s.options]\n  BinaryName = \"/usr/local/bin/crun\"\n  SystemdCgroup = %s\n' '$base' '$base' '${sysd:-true}' >> /etc/containerd/config.toml"
  node systemctl restart containerd
  sleep 3
fi

kubectl apply -f - <<'EOF'
apiVersion: node.k8s.io/v1
kind: RuntimeClass
metadata:
  name: crun
handler: crun
EOF
kubectl run on-crun --image=busybox:1.37 --restart=Never \
  --overrides='{"spec":{"runtimeClassName":"crun"}}' -- sleep 3600 >/dev/null
kubectl wait --for=condition=Ready pod/on-crun --timeout=120s >/dev/null

id="$(node crictl pods --name on-crun -q)"
log "The shim for this Pod"
node ps -eo pid,args | grep "[c]ontainerd-shim.*$id" | cut -c1-90

log "What containerd recorded for its container"
cid="$(node crictl ps --pod "$id" -q | head -1)"
node crictl inspect "$cid" | grep -iE '"(runtimeType|binary_?name)"' || echo "(fields not shown by this crictl version)"

log "Who knows about the container: crun's state dir for the k8s.io namespace"
node crun --root /run/containerd/runc/k8s.io list 2>/dev/null | head -5 || true

kubectl delete pod on-crun --wait=false >/dev/null
