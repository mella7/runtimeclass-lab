#!/usr/bin/env bash
# Create the one-node kind cluster.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib.sh
need docker kind kubectl

if [ ! -e /dev/kvm ]; then
  echo "note: /dev/kvm not found. gVisor will work, urunc will not."
  echo "      Creating the cluster without the KVM mount."
  sed '/extraMounts/,$d' kind/cluster.yaml > /tmp/rclab-cluster.yaml
  CONFIG=/tmp/rclab-cluster.yaml
else
  CONFIG=kind/cluster.yaml
fi

log "Creating kind cluster '$CLUSTER'"
kind create cluster --name "$CLUSTER" --config "$CONFIG"
kubectl wait --for=condition=Ready "node/$NODE" --timeout=180s

log "containerd version on the node"
node containerd --version
log "Config version (2 = containerd 1.x layout, 3 = containerd 2.x layout)"
node grep -m1 '^version' /etc/containerd/config.toml || echo "(no version line)"
