#!/usr/bin/env bash
# Claim: the sandbox policy trusts the RuntimeClass *name*. You can't edit the
# handler in place, but delete + recreate swaps it, and the policy keeps passing.
# Restores the real RuntimeClass at the end.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib.sh

kubectl get validatingadmissionpolicy require-sandboxed-runtime >/dev/null 2>&1 \
  || die "run scripts/35-policy-demo.sh first"

restore() {
  kubectl -n untrusted delete pod trap --ignore-not-found --wait=false >/dev/null
  kubectl delete runtimeclass sandboxed --ignore-not-found >/dev/null
  kubectl apply -f manifests/runtimeclass-gvisor.yaml >/dev/null
  echo "restored RuntimeClass sandboxed -> runsc"
}
trap restore EXIT

log "Try to point 'sandboxed' at runc in place"
kubectl patch runtimeclass sandboxed --type=merge -p '{"handler":"runc"}' 2>&1 | tail -1 || true

log "Delete it and recreate it with handler: runc"
kubectl delete runtimeclass sandboxed >/dev/null
kubectl apply -f - <<'EOF'
apiVersion: node.k8s.io/v1
kind: RuntimeClass
metadata:
  name: sandboxed
handler: runc
EOF

log "A 'sandboxed' Pod in the protected namespace"
kubectl -n untrusted run trap --image=busybox:1.37 --restart=Never \
  --overrides='{"spec":{"runtimeClassName":"sandboxed"}}' -- sleep 3600
kubectl -n untrusted wait --for=condition=Ready pod/trap --timeout=120s >/dev/null

log "Which kernel does it see?"
echo "node: $(node uname -r)"
echo "pod:  $(kubectl -n untrusted exec trap -- uname -r)"
echo "Same kernel: the policy passed, the Pod is not sandboxed."
