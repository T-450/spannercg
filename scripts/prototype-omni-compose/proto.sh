#!/usr/bin/env bash
# PROTOTYPE - throwaway. One command: ./proto.sh
set -euo pipefail
cd "$(dirname "$0")"

dc() { docker compose -f compose.yml ${PROTO_OVERRIDE:+-f "$PROTO_OVERRIDE"} "$@"; }

# cli <repo-dir> <args...>: run spannercg with that repo mounted at /repo.
cli() {
  local dir; dir="$(cd "$1" && pwd)"; shift
  dc run --rm -T --no-deps -v "$dir:/repo" ${REPO_ID:+-e SPANNERCG_REGISTRY_REPO_ID="$REPO_ID"} cli "$@"
}

index() { # <repo-dir> <repo-id>
  # --no-local-state: write nothing into the repo. --store-source: let agents
  # read the code later without the repo being mounted.
  REPO_ID="$2" cli "$1" index --no-local-state --store-source
}

up() {
  dc build setup
  dc up -d
  echo "Dashboard: http://127.0.0.1:${DASHBOARD_PORT:-7317}/"
}

demo() {
  up
  local d; d="$(mktemp -d)"; trap "rm -rf '$d'" EXIT
  mkdir "$d/orders" "$d/billing"
  cat > "$d/orders/orders.ts" <<'TS'
export function reserveStock(sku: string): boolean { return sku.length > 0; }
export function placeOrder(sku: string): string {
  if (!reserveStock(sku)) throw new Error('out of stock');
  return 'order-' + sku;
}
TS
  cat > "$d/billing/billing.py" <<'PY'
def compute_tax(amount):
    return amount * 0.2

def charge_customer(amount):
    return amount + compute_tax(amount)
PY
  index "$d/orders" demo/orders
  index "$d/billing" demo/billing
  state
}

state() {
  echo; echo "== containers"; dc ps -a --format 'table {{.Service}}\t{{.Status}}'
  echo; echo "== repos"; cli . repos
}

case "${1:-demo}" in
  demo)  demo ;;
  up)    up ;;
  index) index "${2:?repo dir}" "${3:?repo id, e.g. acme/api}"; state ;;
  state) state ;;
  mcp)   cli "${2:-.}" serve --mcp ;;   # stdio MCP server for your agent
  down)  dc down ;;                    # keeps indexed data
  wipe)  dc down -v ;;                 # deletes indexed data
  *)     echo "usage: $0 [demo|up|index <dir> <id>|state|mcp [dir]|down|wipe]" >&2; exit 2 ;;
esac
