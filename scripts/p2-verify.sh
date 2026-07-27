#!/usr/bin/env bash
# p2-verify.sh — P2 live end-to-end check runbook for the UCP resale demo.
#
# Usage:
#   ./scripts/p2-verify.sh              Print the full numbered runbook (read this first).
#   ./scripts/p2-verify.sh --server     Start the mock API server (blocks; run in a separate terminal).
#   ./scripts/p2-verify.sh --simulate   Fire POST /admin/simulate-buyer (listed → buyerCommitted).
#   ./scripts/p2-verify.sh --transfer   Fire POST /orders/ord_demo_001/transfer (buyerCommitted → transferred).
#                                        Note: ungated in P2; Face ID gate arrives in P5.
#
# Prerequisites: server must already be running for --simulate / --transfer.

set -euo pipefail

BASE_URL="http://127.0.0.1:8000"
ORDER_ID="ord_demo_001"
TOKEN="demo-mock-token"
VENV="server/.venv"

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

json_pretty() {
  if command -v python3 &>/dev/null; then
    python3 -m json.tool
  else
    cat
  fi
}

# ---------------------------------------------------------------------------
# --server
# ---------------------------------------------------------------------------

if [[ "${1:-}" == "--server" ]]; then
  if [[ ! -x "$VENV/bin/uvicorn" ]]; then
    echo "ERROR: venv not found at $VENV"
    echo
    echo "Create it with:"
    echo "  python3 -m venv server/.venv"
    echo "  server/.venv/bin/pip install -r server/requirements.txt"
    exit 1
  fi

  LAN_IP=$(ipconfig getifaddr en0 2>/dev/null || echo "<unknown>")
  echo "Starting mock API server…"
  echo "  LAN IP: $LAN_IP (physical device: UCP_BASE_URL=http://$LAN_IP:8000)"
  echo
  # --host 0.0.0.0 so a physical device on the same Wi-Fi can reach the server.
  exec "$VENV/bin/uvicorn" server.main:app --host 0.0.0.0 --port 8000
fi

# ---------------------------------------------------------------------------
# --simulate
# ---------------------------------------------------------------------------

if [[ "${1:-}" == "--simulate" ]]; then
  echo "==> POST /admin/simulate-buyer"
  curl -s -X POST "$BASE_URL/admin/simulate-buyer" | json_pretty
  echo
  exit 0
fi

# ---------------------------------------------------------------------------
# --transfer
# ---------------------------------------------------------------------------

if [[ "${1:-}" == "--transfer" ]]; then
  echo "==> POST /orders/$ORDER_ID/transfer  (ungated — Face ID gate arrives in P5)"
  curl -s -X POST \
    -H "Authorization: Bearer $TOKEN" \
    "$BASE_URL/orders/$ORDER_ID/transfer" | json_pretty
  echo
  exit 0
fi

# ---------------------------------------------------------------------------
# No-arg: print the full numbered runbook
# ---------------------------------------------------------------------------

cat <<'RUNBOOK'
=============================================================
  P2 LIVE END-TO-END RUNBOOK — UCP Resale Demo
  Exit criterion: create listing → fire simulate-buyer from
  laptop → app shows buyerCommitted within one poll interval (2s)
=============================================================

STEP 1 — Start the mock API server (separate terminal, repo root)

    ./scripts/p2-verify.sh --server

    The server binds 0.0.0.0:8000.
    Your LAN IP is printed on startup — note it for the device step.

    If the venv is missing, the script prints the create/install commands.

--------------------------------------------------------------

STEP 2 — Launch the app

    Simulator (default):
        ./run.sh
        The app defaults to http://127.0.0.1:8000 — no env override needed.

    Physical device on the same LAN Wi-Fi:
        UCP_BASE_URL=http://<LAN_IP>:8000 xcodebuild \
          -scheme WalletDemo \
          -destination 'id=<UDID>' \
          -allowProvisioningUpdates \
          build
        Then install with devicectl or Xcode.
        NOTE: run.sh is Simulator-only; use xcodebuild + devicectl for device.

--------------------------------------------------------------

STEP 3 — Navigate to the listing flow inside the app

    a. Open the Messages thread (MessagesThreadView).
    b. Tap "Ask Siri" → the Siri planner screen (SiriChatView) appears.
    c. Tap "List my ticket for resale".
    d. The order-tracking screen appears.
       EXPECTED state: listed
       (The app has just fired POST /listings → server returned 201 with
        state: listed and pre-created orderId = ord_demo_001.)

--------------------------------------------------------------

STEP 4 — Trigger the simulated buyer (from the laptop)

    ./scripts/p2-verify.sh --simulate

    Equivalent raw curl:
        curl -s -X POST http://127.0.0.1:8000/admin/simulate-buyer

    The server moves the order from listed → buyerCommitted.
    Admin route — no Authorization header required (C2).

--------------------------------------------------------------

STEP 5 — Confirm the state flip in the app

    EXPECTED: within one 2-second poll interval the tracking screen
    updates from listed to buyerCommitted.

    If it does not flip:
      • Confirm the server responded 200 to simulate-buyer (step 4 output).
      • Check the app's base URL matches the server address.
      • The poll interval is 2s; wait up to 4s before diagnosing further.

--------------------------------------------------------------

STEP 6 (optional) — Fire the ungated transfer

    ./scripts/p2-verify.sh --transfer

    Equivalent raw curl:
        curl -s -X POST \
          -H "Authorization: Bearer demo-mock-token" \
          http://127.0.0.1:8000/orders/ord_demo_001/transfer

    EXPECTED server response: { "state": "transferred", … }
    EXPECTED app: tracking screen flips to transferred on next poll.

    *** INTENTIONALLY UNGATED IN P2 ***
    The Face ID gate (LAContext) is wired in P5. Today the endpoint
    is callable directly — that is the correct P2 behavior per the contract.

--------------------------------------------------------------

REFERENCE — Canonical values

    Base URL:    http://127.0.0.1:8000
    Order ID:    ord_demo_001
    Listing ID:  lst_demo_001  (returned by POST /listings)
    Ticket ID:   tkt_demo_001
    Mock token:  demo-mock-token
    Poll interval: 2 s

--------------------------------------------------------------
# P7 RUNBOOK TODO: align the pre-seam mock screens (currently
# "World Cup"-themed in MessagesThreadView/SiriChatView) to
# demo-fixtures.json (a concert) before the golden-run recording.
--------------------------------------------------------------
RUNBOOK
