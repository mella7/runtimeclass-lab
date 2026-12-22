#!/usr/bin/env bash
# Install urunc with the project's own urunc-deploy DaemonSet.
# Needs /dev/kvm on the host (see kind/cluster.yaml).
# Steps follow https://urunc.io/tutorials/Running-urunc-with-kind/
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib.sh
need docker kubectl

node test -e /dev/kvm || die "/dev/kvm is not visible inside the node, urunc can't boot guests"

# Pin with URUNC_REF=<tag or commit> for repeatable runs.
BASE="https://raw.githubusercontent.com/urunc-dev/urunc/${URUNC_REF:-main}/deployment/urunc-deploy"

log "Applying urunc-deploy (RBAC + DaemonSet)"
kubectl apply -f "$BASE/urunc-rbac/urunc-rbac.yaml"
kubectl apply -f "$BASE/urunc-deploy/base/urunc-deploy.yaml"

log "Waiting for the node label urunc.io/urunc-runtime=true"
kubectl wait --for=jsonpath='{.metadata.labels.urunc\.io/urunc-runtime}'=true \
  "node/$NODE" --timeout=300s

log "Creating the RuntimeClass"
kubectl apply -f "$BASE/runtimeclasses/runtimeclass.yaml"
kubectl get runtimeclass

log "What urunc-deploy added to containerd"
node sh -c "containerd config dump | grep -A6 'runtimes.urunc\]'"
