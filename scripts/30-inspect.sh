#!/usr/bin/env bash
# Start one Pod per runtime and print everything Step 4 of the post talks about:
# the handler each Pod got, the shim processes, the process trees and the
# overhead that admission copied into the Pod.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib.sh
need docker kubectl

PODS=(demo-runc)
kubectl get runtimeclass sandboxed >/dev/null 2>&1 && PODS+=(demo-gvisor)
kubectl get runtimeclass urunc >/dev/null 2>&1 && PODS+=(demo-urunc)

for p in "${PODS[@]}"; do
  kubectl apply -f "manifests/pods/$p.yaml"
done
for p in "${PODS[@]}"; do
  kubectl wait --for=condition=Ready "pod/$p" --timeout=300s
done

log "What admission wrote into each Pod (overhead + nodeSelector)"
for p in "${PODS[@]}"; do
  printf '%-12s overhead=%s nodeSelector=%s\n' "$p" \
    "$(kubectl get pod "$p" -o jsonpath='{.spec.overhead}')" \
    "$(kubectl get pod "$p" -o jsonpath='{.spec.nodeSelector}')"
done

log "crictl pods (see the RUNTIME column)"
node crictl pods

log "Runtime handler per sandbox"
for id in $(node crictl pods -q); do
  json="$(node crictl inspectp "$id")"
  name="$(grep -m1 '"name":' <<<"$json" | cut -d'"' -f4)"
  handler="$(grep -m1 '"runtimeHandler":' <<<"$json" | cut -d'"' -f4 || true)"
  printf '%-40s %s\n' "$name" "${handler:-(empty = default runc)}"
done

log "Shim processes (one per Pod, -id is the sandbox ID)"
node sh -c "ps -eo pid,args | grep [c]ontainerd-shim"

log "Process tree under each shim"
for pid in $(node sh -c "pgrep -f containerd-shim"); do
  node sh -c "command -v pstree >/dev/null && pstree -p $pid || ps --ppid $pid -o pid,args" || true
  echo
done
