#!/usr/bin/env bash
# demo-preflight.sh — Pre-flight checks for the UCP resale demo.
#
# Usage:
#   ./scripts/demo-preflight.sh          Run all automated checks then print manual checklist.
#
# Environment:
#   UCP_BASE_URL   Override the default base URL (default: http://127.0.0.1:8000).
#
# Automated checks exit nonzero if any check fails.
# Manual checklist is printed for human confirmation regardless.

set -euo pipefail

BASE="${UCP_BASE_URL:-http://127.0.0.1:8000}"
TOKEN="demo-mock-token"
EXPECTED_COMP_COUNT=6
ORDER_ID="ord_demo_001"
SERIAL="tkt_demo_001"

PASSES=(
    "passes/ticket-owned.pkpass"
    "passes/ticket-listed.pkpass"
    "passes/ticket-transferred.pkpass"
)

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

PASS=0
FAIL=0

check_pass() { echo "  PASS  $1"; (( PASS++ )) || true; }
check_fail() { echo "  FAIL  $1"; (( FAIL++ )) || true; }

# ---------------------------------------------------------------------------
# PART 1 — Automated checks
# ---------------------------------------------------------------------------

echo "============================================================="
echo "  DEMO PREFLIGHT — Automated Checks"
echo "  Base URL: $BASE"
echo "============================================================="
echo

# Guard: probe reachability before the server-dependent checks.
SERVER_UP=false
if curl -fsS --connect-timeout 3 "$BASE/comps?event=preflight" \
        -H "Authorization: Bearer $TOKEN" >/dev/null 2>&1; then
    SERVER_UP=true
fi

# Check 1 — Server reachable
echo "[1] Server reachable"
if [[ "$SERVER_UP" == "true" ]]; then
    check_pass "GET $BASE/comps returned 200"
else
    check_fail "Server unreachable at $BASE — start it with: ./scripts/p2-verify.sh --server"
fi

# Check 2 — /comps returns exactly 6 fixture comps
echo
echo "[2] /comps returns $EXPECTED_COMP_COUNT fixture comps"
if [[ "$SERVER_UP" == "true" ]]; then
    COMP_JSON=$(curl -fsS "$BASE/comps?event=preflight" \
        -H "Authorization: Bearer $TOKEN")
    ACTUAL=$(python3 -c "import json,sys; d=json.loads(sys.stdin.read()); print(len(d['comps']))" <<< "$COMP_JSON")
    if [[ "$ACTUAL" == "$EXPECTED_COMP_COUNT" ]]; then
        check_pass "comps count = $ACTUAL"
    else
        check_fail "comps count = $ACTUAL (expected $EXPECTED_COMP_COUNT)"
    fi
else
    check_fail "Skipped — server unreachable"
fi

# Check 3 — Fresh state: GET /orders/ord_demo_001 returns 404
echo
echo "[3] Fresh state: GET /orders/$ORDER_ID returns 404"
if [[ "$SERVER_UP" == "true" ]]; then
    STATUS=$(curl -o /dev/null -s -w "%{http_code}" \
        -H "Authorization: Bearer $TOKEN" \
        "$BASE/orders/$ORDER_ID")
    if [[ "$STATUS" == "404" ]]; then
        check_pass "HTTP $STATUS — no active order (clean state)"
    else
        check_fail "HTTP $STATUS — expected 404; order may already exist (reset server state)"
    fi
else
    check_fail "Skipped — server unreachable"
fi

# Check 4 — Bundled pass serials (local; no server needed)
echo
echo "[4] Bundled pass serials == \"$SERIAL\""
REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
for PASS_FILE in "${PASSES[@]}"; do
    ABS="$REPO_ROOT/$PASS_FILE"
    if [[ ! -f "$ABS" ]]; then
        check_fail "$PASS_FILE — file not found"
        continue
    fi
    ACTUAL_SERIAL=$(unzip -p "$ABS" pass.json 2>/dev/null \
        | python3 -c "import json,sys; print(json.load(sys.stdin)['serialNumber'])")
    if [[ "$ACTUAL_SERIAL" == "$SERIAL" ]]; then
        check_pass "$PASS_FILE  serialNumber=$ACTUAL_SERIAL"
    else
        check_fail "$PASS_FILE  serialNumber=$ACTUAL_SERIAL (expected $SERIAL)"
    fi
done

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------

echo
echo "-------------------------------------------------------------"
echo "  Automated results: $PASS passed, $FAIL failed"
echo "-------------------------------------------------------------"
echo

if [[ "$FAIL" -gt 0 ]]; then
    # Print the manual checklist before exiting so the operator sees it.
    # (The nonzero exit below will abort the demo if used in a pipeline.)
    AUTOMATED_OK=false
else
    AUTOMATED_OK=true
fi

# ---------------------------------------------------------------------------
# PART 2 — Manual checklist (printed regardless of automated results)
# ---------------------------------------------------------------------------

cat <<'CHECKLIST'
=============================================================
  DEMO PREFLIGHT — Manual Checklist (confirm by hand)
=============================================================

  [ ] Signed OWNED pass is installed in Wallet on the demo device.
      (tap the pass — it should open with team flags + QR code)

  [ ] Device is on the demo Wi-Fi network.
      (Settings → Wi-Fi — confirm SSID before starting)

  [ ] Apple Intelligence ready  OR  -ForceCannedPlan decision made.
      If AI is unavailable today, confirm the canned-plan flag is set
      in the build so the Siri planner falls through to the mock.

  [ ] Face ID enrolled on the demo device.
      (Settings → Face ID & Passcode → check enrollment)

  [ ] Notification permission granted for WalletDemo.
      (Settings → Notifications → WalletDemo → Allow Notifications ON)

  [ ] Focus / Do Not Disturb is OFF.
      (swipe down Control Centre — no crescent moon icon active)

  [ ] Screen recording is armed.
      (Control Centre → Screen Record button shows ready state)

  [ ] Laptop `simulate-buyer` alias is ready.
      Test it now (server must be running):
          curl -s -X POST $BASE/admin/simulate-buyer

=============================================================
CHECKLIST

if [[ "$AUTOMATED_OK" == "false" ]]; then
    echo "ERROR: $FAIL automated check(s) failed — fix before the demo."
    exit 1
fi

echo "All automated checks passed. Review the manual checklist above."
