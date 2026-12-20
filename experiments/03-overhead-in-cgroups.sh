#!/usr/bin/env bash
# Claim: RuntimeClass overhead isn't only for the scheduler. The kubelet adds it
# to the Pod-level cgroup. demo-runc and demo-gvisor have the same 32Mi limit;
# the gVisor one should get 32Mi + 64Mi.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib.sh

for p in demo-runc demo-gvisor; do
  kubectl get pod "$p" >/dev/null 2>&1 || die "$p not found, run scripts/30-inspect.sh first"
done

mib() { awk -v b="$1" 'BEGIN{ if (b=="max") print "max"; else printf "%d MiB", b/1048576 }'; }

for p in demo-runc demo-gvisor; do
  dir="$(pod_cgroup "$p")"
  [ -n "$dir" ] || die "no cgroup found for $p"
  max="$(node cat "$dir/memory.max")"
  printf '%-12s spec.overhead=%-34s pod memory.max=%s (%s)\n' "$p" \
    "$(kubectl get pod "$p" -o jsonpath='{.spec.overhead}')" "$max" "$(mib "$max")"
done

log "What runsc was told (look for --total-memory)"
node sh -c "ps -eo args | grep [r]unsc-sandbox | grep -o -- '--total-memory [0-9]*'" || true
