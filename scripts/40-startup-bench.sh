#!/usr/bin/env bash
# Measure Pod startup per runtime, two ways, from `kubectl apply`:
#   ready_s - until Kubernetes reports the Pod Ready (the process started)
#   http_s  - until nginx inside the Pod actually answers an HTTP request
# The second one is the honest number: for urunc, "Ready" means QEMU started,
# not that the unikernel finished booting.
# Runs one Pod at a time on purpose (small laptops, cleaner numbers).
#
#   RUNS=10 ./scripts/40-startup-bench.sh            # default RUNS=5
#
# Writes results/startup.csv (runtime,run,ready_s,http_s) and prints medians.
# Images are pulled once before timing, and the first run per runtime is a
# warm-up that is not recorded, so image pulls don't end up in the numbers.
#
# Caveats worth writing next to any chart you make from this:
# - "Ready" means the container process started (no readiness probe).
# - http_s is measured by curl from inside the node to the Pod IP.
# - urunc uses a unikernel nginx image, runc and gVisor use nginx:alpine.
#   Same app, not the same bytes.
# - kind runs the node inside a container, so absolute numbers are higher
#   than on a real node. Compare runtimes with each other, not with others' blogs.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib.sh
need kubectl awk sort

RUNS="${RUNS:-5}"
OUT="results/startup.csv"
mkdir -p results
echo "runtime,run,ready_s,http_s" > "$OUT"
node sh -c 'command -v curl >/dev/null' || die "curl is missing inside the kind node"

# runtime label | runtimeClassName ("" = default) | image
CASES=("runc||nginx:1.27-alpine")
kubectl get runtimeclass sandboxed >/dev/null 2>&1 && CASES+=("gvisor|sandboxed|nginx:1.27-alpine")
kubectl get runtimeclass urunc >/dev/null 2>&1 && \
  CASES+=("urunc|urunc|harbor.nbfc.io/nubificus/urunc/nginx-qemu-unikraft-initrd:latest")

pod_yaml() { # name runtimeClassName image
  cat <<EOF
apiVersion: v1
kind: Pod
metadata:
  name: $1
  labels: {app: rclab-bench}
spec:
  ${2:+runtimeClassName: $2}
  terminationGracePeriodSeconds: 0
  containers:
  - name: app
    image: $3
    imagePullPolicy: IfNotPresent
EOF
}

now() { date +%s.%N; }

log "Pulling images once"
for c in "${CASES[@]}"; do
  img="${c##*|}"
  node crictl pull "$img" >/dev/null
done

for c in "${CASES[@]}"; do
  IFS='|' read -r label rc img <<<"$c"
  log "Runtime: $label (${RUNS} runs + 1 warm-up)"
  for i in $(seq 0 "$RUNS"); do
    name="bench-${label}-${i}"
    t0="$(now)"
    pod_yaml "$name" "$rc" "$img" | kubectl apply -f - >/dev/null
    kubectl wait --for=condition=Ready "pod/$name" --timeout=300s >/dev/null
    t1="$(now)"
    ip="$(kubectl get pod "$name" -o jsonpath='{.status.podIP}')"
    # Poll from inside the node until nginx answers (max ~60s).
    node sh -c "for n in \$(seq 1 1200); do curl -s -o /dev/null --max-time 1 http://$ip/ && exit 0; sleep 0.05; done; exit 1" \
      || die "$name never answered on http://$ip/"
    t2="$(now)"
    kubectl delete pod "$name" --wait=true >/dev/null
    ready="$(awk -v a="$t0" -v b="$t1" 'BEGIN{printf "%.3f", b-a}')"
    http="$(awk -v a="$t0" -v b="$t2" 'BEGIN{printf "%.3f", b-a}')"
    if [ "$i" -eq 0 ]; then
      echo "  warm-up: ready ${ready}s, http ${http}s (not recorded)"
    else
      echo "  run $i: ready ${ready}s, http ${http}s"
      echo "${label},${i},${ready},${http}" >> "$OUT"
    fi
  done
done

median() { sort -n | awk '{a[NR]=$1} END{m=(NR%2)?a[(NR+1)/2]:(a[NR/2]+a[NR/2+1])/2; printf "%.3f", m}'; }

log "Median startup time (s)"
printf '%-8s %8s %8s\n' runtime ready http
for c in "${CASES[@]}"; do
  label="${c%%|*}"
  r="$(grep "^${label}," "$OUT" | cut -d, -f3 | median)"
  h="$(grep "^${label}," "$OUT" | cut -d, -f4 | median)"
  printf '%-8s %8s %8s\n' "$label" "$r" "$h"
done
echo
echo "Raw numbers: $OUT"
