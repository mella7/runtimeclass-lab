#!/usr/bin/env bash
# Install gVisor (runsc + containerd-shim-runsc-v1) into the kind node,
# register the "runsc" handler with containerd and create the RuntimeClass.
#
# This is the whole "node side" of the blog post done by hand:
#   1. put the shim binary in PATH
#   2. add an entry to containerd's runtimes table
#   3. restart containerd
#   4. label the node so the RuntimeClass nodeSelector matches
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib.sh
need docker kubectl curl sha512sum tar bzip2

ARCH="$(uname -m)"
# Pin with GVISOR_RELEASE=20261214 (a yyyymmdd release) for repeatable runs.
URL="https://storage.googleapis.com/gvisor/releases/release/${GVISOR_RELEASE:-latest}/${ARCH}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

log "Downloading gVisor for ${ARCH}"
( cd "$TMP"
  curl -fsSLO "${URL}/gvisor.tar.bz2"
  curl -fsSLO "${URL}/gvisor.tar.bz2.sha512"
  sha512sum -c gvisor.tar.bz2.sha512
  mkdir out && tar -xjf gvisor.tar.bz2 -C out )

log "Copying runsc, the shim and gvisor-bin/ into the node"
for f in "$TMP"/out/*; do
  docker cp "$f" "$NODE:/usr/local/bin/"
done
node runsc --version | head -1

log "Registering the 'runsc' handler in containerd"
if node grep -q 'runtimes.runsc\]' /etc/containerd/config.toml; then
  echo "already registered, skipping"
else
  VERSION="$(node sh -c "grep -m1 '^version' /etc/containerd/config.toml | tr -dc '0-9'")"
  if [ "$VERSION" = "3" ]; then
    TABLE='plugins."io.containerd.cri.v1.runtime".containerd.runtimes.runsc'
  else
    TABLE='plugins."io.containerd.grpc.v1.cri".containerd.runtimes.runsc'
  fi
  node sh -c "printf '\n[%s]\n  runtime_type = \"io.containerd.runsc.v1\"\n' '$TABLE' >> /etc/containerd/config.toml"
  node systemctl restart containerd
  sleep 3
fi
node sh -c "containerd config dump | grep -A2 'runtimes.runsc\]'"

log "Labelling the node"
kubectl label node "$NODE" sandbox.mella7.me/gvisor=true --overwrite

log "Creating the RuntimeClass"
kubectl apply -f manifests/runtimeclass-gvisor.yaml
kubectl get runtimeclass
