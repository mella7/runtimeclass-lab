#!/usr/bin/env bash
# Claim: shims are not children of containerd. Restart containerd and every
# shim, and every container under it, keeps its PID and keeps serving.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib.sh

kubectl get pod demo-runc >/dev/null 2>&1 || die "run scripts/30-inspect.sh first"
ip="$(kubectl get pod demo-runc -o jsonpath='{.status.podIP}')"

shims() { node ps -eo pid,ppid,args | awk '$3 ~ /containerd-shim/ {print $1, "ppid="$2}' | sort; }

log "Before: containerd PID $(node pgrep -x containerd), shims:"
before="$(shims)"; echo "$before"

log "Restarting containerd"
node systemctl restart containerd
sleep 5

log "After: containerd PID $(node pgrep -x containerd), shims:"
after="$(shims)"; echo "$after"

if [ "$before" = "$after" ]; then
  echo "same shims, same PIDs"
else
  echo "shim list changed, see above"
fi

log "demo-runc still serving?"
node curl -s -o /dev/null -w 'HTTP %{http_code}\n' "http://$ip/"
kubectl get pods -o wide | grep demo- || true
