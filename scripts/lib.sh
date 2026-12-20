# shellcheck shell=bash
# Shared settings for the lab scripts. Sourced, not run.
CLUSTER="${CLUSTER:-rclab}"
NODE="${CLUSTER}-control-plane"

log() { printf '\n==> %s\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

need() {
  for bin in "$@"; do
    command -v "$bin" >/dev/null 2>&1 || die "'$bin' is not installed"
  done
}

# Run a command inside the kind node.
node() { docker exec "$NODE" "$@"; }
