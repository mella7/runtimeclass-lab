#!/usr/bin/env bash
# Show the enforcement section of the post: in the "untrusted" namespace a Pod
# without a sandboxed RuntimeClass is refused, one with it is accepted.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib.sh
need kubectl

kubectl apply -f manifests/policy/untrusted-namespace.yaml
kubectl apply -f manifests/policy/require-sandboxed-runtime.yaml
sleep 2   # give the API server a moment to load the policy

log "Pod without runtimeClassName (expected: refused)"
if kubectl -n untrusted run plain --image=nginx:1.27-alpine --restart=Never 2>&1; then
  echo "unexpected: the Pod was accepted"
else
  echo "refused, as expected"
fi

log "Pod with runtimeClassName: sandboxed (expected: accepted)"
kubectl -n untrusted run boxed --image=nginx:1.27-alpine --restart=Never \
  --overrides='{"spec":{"runtimeClassName":"sandboxed"}}'
kubectl -n untrusted wait --for=condition=Ready pod/boxed --timeout=120s
kubectl -n untrusted delete pod boxed --wait=false
