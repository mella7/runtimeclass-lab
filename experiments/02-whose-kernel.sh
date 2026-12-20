#!/usr/bin/env bash
# Ask each runtime the same question: which kernel am I talking to?
# runc answers with the host kernel, gVisor answers with the Sentry.
# urunc has no shell to ask, so we read the unikernel's boot log instead.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib.sh

make_pod() { # name runtimeClassName
  kubectl run "$1" --image=busybox:1.37 --restart=Never \
    ${2:+--overrides="{\"spec\":{\"runtimeClassName\":\"$2\"}}"} -- sleep 3600 >/dev/null
}

make_pod kernel-runc ""
has_rc sandboxed && make_pod kernel-gvisor sandboxed
kubectl wait --for=condition=Ready pod/kernel-runc --timeout=120s >/dev/null

log "host (the kind node)"
node uname -r

log "runc"
kubectl exec kernel-runc -- uname -r
kubectl exec kernel-runc -- sh -c 'dmesg 2>&1 | head -3'

if has_rc sandboxed; then
  kubectl wait --for=condition=Ready pod/kernel-gvisor --timeout=120s >/dev/null
  log "gVisor"
  kubectl exec kernel-gvisor -- uname -r
  kubectl exec kernel-gvisor -- sh -c 'dmesg 2>&1 | head -5'
fi

if kubectl get pod demo-urunc >/dev/null 2>&1; then
  log "urunc (no shell inside a unikernel, so: boot log)"
  kubectl logs demo-urunc --tail=15 || true
  log "and kubectl exec, for the record"
  kubectl exec demo-urunc -- uname -r 2>&1 | tail -1 || true
else
  echo "(run scripts/30-inspect.sh first to get demo-urunc)"
fi

kubectl delete pod kernel-runc kernel-gvisor --ignore-not-found --wait=false >/dev/null
