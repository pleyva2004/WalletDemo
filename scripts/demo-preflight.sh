#!/usr/bin/env bash
# demo-preflight.sh — Pre-flight checks for the UCP resale demo.
#
# Usage:
#   ./scripts/demo-preflight.sh          Run V1-required checks, then print manual
#                                        confirmations and V2-only checklist.
#
# Environment:
#   UCP_BASE_URL   Override the default base URL (default: http://127.0.0.1:8000).
#
# Exit code: nonzero if any V1-REQUIRED automated check fails.
# V2-only items never affect exit code.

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

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

PASS=0
FAIL=0

check_pass() { echo "  PASS  $1"; (( PASS++ )) || true; }
check_fail() { echo "  FAIL  $1"; (( FAIL++ )) || true; }

# ---------------------------------------------------------------------------
# V1-REQUIRED — Automated checks (any failure → nonzero exit)
# ---------------------------------------------------------------------------

echo "============================================================="
echo "  DEMO PREFLIGHT — V1-Required Checks"
echo "  Base URL: $BASE"
echo "============================================================="
echo

# Guard: probe reachability before server-dependent checks.
SERVER_UP=false
if curl -fsS --connect-timeout 3 \
        -H "Authorization: Bearer $TOKEN" \
        "$BASE/comps?event=preflight" >/dev/null 2>&1; then
    SERVER_UP=true
fi

# Check 1 — Server reachable
echo "[1] Server reachable at $BASE"
if [[ "$SERVER_UP" == "true" ]]; then
    check_pass "GET $BASE/comps returned 200"
else
    check_fail "Server unreachable at $BASE — start it with: ./scripts/p2-verify.sh --server"
fi

# Check 2 — /comps returns exactly 6 fixture comps
echo
echo "[2] /comps returns $EXPECTED_COMP_COUNT fixture comps"
if [[ "$SERVER_UP" == "true" ]]; then
    COMP_JSON=$(curl -fsS \
        -H "Authorization: Bearer $TOKEN" \
        "$BASE/comps?event=preflight")
    ACTUAL=$(python3 -c \
        "import json,sys; d=json.loads(sys.stdin.read()); print(len(d['comps']))" \
        <<< "$COMP_JSON")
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

# Check 5 — A Simulator is booted (local; no server needed)
echo
echo "[5] Simulator booted"
if xcrun simctl list devices booted 2>/dev/null | grep -q "Booted"; then
    check_pass "At least one Simulator device is Booted"
else
    check_fail "No Booted Simulator found — run: open -a Simulator (or xcrun simctl boot <UDID>)"
fi

# ---------------------------------------------------------------------------
# Check 6 — Foundation Models / Apple Intelligence (operator prompt, not automated)
# ---------------------------------------------------------------------------

echo
echo "[6] Foundation Models / Apple Intelligence"
echo "  Run: ./scripts/p3-verify.sh --check"
echo
echo "  ACTION REQUIRED — decide before the demo:"
echo "    • If Apple Intelligence IS ready on the Simulator → no flag needed."
echo "    • If Apple Intelligence is NOT ready            → launch the app with"
echo "        -ForceCannedPlan YES"
echo "      so the Siri planner falls through to the mock plan."
echo "  (This cannot be verified headlessly — operator confirmation required.)"

# ---------------------------------------------------------------------------
# V1-Required summary
# ---------------------------------------------------------------------------

echo
echo "-------------------------------------------------------------"
echo "  V1-Required automated results: $PASS passed, $FAIL failed"
echo "-------------------------------------------------------------"
echo

if [[ "$FAIL" -gt 0 ]]; then
    AUTOMATED_OK=false
else
    AUTOMATED_OK=true
fi

# ---------------------------------------------------------------------------
# V1 Manual confirmations (printed regardless of automated results)
# ---------------------------------------------------------------------------

cat <<'MANUAL'
=============================================================
  V1 DEMO — Manual Confirmations (confirm by hand)
=============================================================

  [ ] Device / Simulator is on the demo Wi-Fi network.
      (Settings → Wi-Fi — confirm SSID before starting)

  [ ] Focus / Do Not Disturb is OFF.
      (Control Centre — no crescent moon icon active)

  [ ] Screen recording is armed.
      (Control Centre → Screen Record button shows ready state)

  [ ] Laptop `simulate-buyer` alias is ready.
      Test it now (server must be running):
          curl -s -X POST "$BASE/admin/simulate-buyer"

  [ ] Demo-buyer flow confirmed ready.
      (second device / account logged in and positioned at buy screen)

=============================================================
MANUAL

# ---------------------------------------------------------------------------
# V2-ONLY — NOT required for the V1 cut (informational only; never fails)
# ---------------------------------------------------------------------------

cat <<'V2'
=============================================================
  V2-ONLY — NOT required for the V1 cut
  (review items below; none affect this script's exit code)
=============================================================

  [ ] V2: Signed OWNED pass installed in Wallet.
          Needs a Pass Type ID certificate.
          (tap the pass — should open with team flags + QR code)

  [ ] V2: APNs .p8 key present and env vars set:
            APNS_KEY_ID
            APNS_TEAM_ID
            APNS_DEVICE_TOKEN
            APNS_TOPIC

  [ ] V2: Real friend phone in demo-fixtures.json.
          Replace the +15555550123 placeholder with an actual number.

=============================================================
V2

# ---------------------------------------------------------------------------
# Final exit
# ---------------------------------------------------------------------------

if [[ "$AUTOMATED_OK" == "false" ]]; then
    echo "ERROR: $FAIL V1-required automated check(s) failed — fix before the demo."
    exit 1
fi

echo "All V1-required automated checks passed. Review the confirmations above."
