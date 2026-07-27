#!/usr/bin/env bash
# demo-buyer-ready.sh — V1 primary "buyer is ready" beat.
#
# Chains, in order, failing loudly if either half fails:
#   1. POST /admin/simulate-buyer        → server moves the order listed → buyerCommitted
#   2. xcrun simctl push booted <bundle> push-fallback.json  → delivers the C6 notification
#
# Prereqs: server up (./scripts/p2-verify.sh --server), a listing already created in the
# app (so the order exists in `listed`), and the app installed on the booted Simulator.
#
# Usage: ./scripts/demo-buyer-ready.sh
# Env:   UCP_BASE_URL  (default http://127.0.0.1:8000)

set -euo pipefail

BASE_URL="${UCP_BASE_URL:-http://127.0.0.1:8000}"
BUNDLE_ID="com.pablo.WalletDemo"
PAYLOAD="push-fallback.json"

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'
  exit 0
fi

fail() { echo "❌ $*" >&2; exit 1; }

echo "① POST ${BASE_URL}/admin/simulate-buyer"
resp="$(curl -fsS -X POST "${BASE_URL}/admin/simulate-buyer")" \
  || fail "simulate-buyer request failed — is the server up (./scripts/p2-verify.sh --server) and a listing created?"
echo "   ${resp}"
echo "${resp}" | grep -q '"state"[[:space:]]*:[[:space:]]*"buyerCommitted"' \
  || fail "server did not report buyerCommitted (order must be 'listed' first): ${resp}"

echo "② xcrun simctl push booted ${BUNDLE_ID} ${PAYLOAD}"
[[ -f "${PAYLOAD}" ]] || fail "${PAYLOAD} not found — run from the repo root."
xcrun simctl push booted "${BUNDLE_ID}" "${PAYLOAD}" \
  || fail "simctl push failed — is a Simulator booted with ${BUNDLE_ID} installed?"

echo "✅ buyer-ready delivered: order → buyerCommitted, C6 notification pushed."
