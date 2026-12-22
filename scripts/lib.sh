# shellcheck shell=bash
# Shared settings for the lab scripts. Sourced, not run.
CLUSTER="${CLUSTER:-rclab}"
NODE="${CLUSTER}-control-plane"
KCTX="kind-${CLUSTER}"

# Always talk to the lab cluster, never to whatever your kubectl points at.
# Some experiments delete RuntimeClasses and install policies.
kubectl() { command kubectl --context "$KCTX" "$@"; }

log() { printf '\n==> %s\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

need() {
  for bin in "$@"; do
    command -v "$bin" >/dev/null 2>&1 || die "'$bin' is not installed"
  done
}

# Run a command inside the kind node.
node() { docker exec "$NODE" "$@"; }

has_rc() { kubectl get runtimeclass "$1" >/dev/null 2>&1; }

# Pod UID -> its cgroup directory on the node (works for systemd and cgroupfs drivers).
pod_cgroup() {
  local uid u
  uid="$(kubectl get pod "$1" ${2:+-n "$2"} -o jsonpath='{.metadata.uid}')"
  u="${uid//-/_}"
  node sh -c "find /sys/fs/cgroup -maxdepth 6 -type d \( -name '*pod${u}.slice' -o -name 'pod${uid}' \) | head -1"
}
