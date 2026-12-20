#!/usr/bin/env bash
# Claim: the API server never checks the handler. A RuntimeClass pointing at a
# handler no node has is accepted, and so is a Pod using it. It only breaks on
# the node, at RunPodSandbox.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib.sh

kubectl apply -f - <<'EOF'
apiVersion: node.k8s.io/v1
kind: RuntimeClass
metadata:
  name: typo
handler: doesnotexist
EOF
kubectl run handler-typo --image=busybox:1.37 --restart=Never \
  --overrides='{"spec":{"runtimeClassName":"typo"}}' -- sleep 3600

log "Both objects were accepted. Waiting for the kubelet to try..."
sleep 15
kubectl get pod handler-typo
kubectl get events --field-selector involvedObject.name=handler-typo \
  -o custom-columns=REASON:.reason,MESSAGE:.message | grep -i sandbox | head -3

kubectl delete pod handler-typo --wait=false >/dev/null
kubectl delete runtimeclass typo >/dev/null
