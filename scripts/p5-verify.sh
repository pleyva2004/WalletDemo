#!/usr/bin/env bash
# p5-verify.sh — P5 live verification runbook for the UCP resale demo.
#                Transfer path: APNs push → deep link → Face ID → transfer.
#
# Usage:
#   ./scripts/p5-verify.sh              Print the full numbered runbook (read this first).
#   ./scripts/p5-verify.sh --check      Verify prerequisites: booted sim / device reachable,
#                                        app installed, push-fallback.json present,
#                                        and env vars set for the real push path.
#   ./scripts/p5-verify.sh --simctl     Deliver the C6 push payload via simctl to the booted
#                                        Simulator (no .p8 required).
#   ./scripts/p5-verify.sh --real       Fire POST /admin/simulate-buyer to trigger the real
#                                        APNs push path (requires APNS_* env + certs/apns.p8).
#
# PUSH PATHS:
#   REAL:      Needs certs/apns.p8 + APNS_KEY_ID + APNS_TEAM_ID + APNS_DEVICE_TOKEN +
#              APNS_TOPIC=com.pablo.WalletDemo in env. The server signs an ES256 JWT and
#              delivers the C6 payload over HTTP/2 to the registered device token.
#              The app prints its APNs device token to the Xcode console on registration;
#              paste it into APNS_DEVICE_TOKEN.
#   SIMULATOR: xcrun simctl push — no certificate required. Delivers the C6 payload
#              (push-fallback.json) directly to the booted Simulator's installed app.
#
# IMPORTANT: This script does NOT bind ports, send real APNs pushes directly, or launch
# the app. --simctl delivers via simctl; --real fires the server's admin endpoint which
# then sends the push. Both require the app to already be running on the target.

set -euo pipefail

BASE_URL="http://127.0.0.1:8000"
ORDER_ID="ord_demo_001"
TOKEN="demo-mock-token"
BUNDLE_ID="com.pablo.WalletDemo"
DEEP_LINK="resaledemo://order/ord_demo_001/transfer"
PUSH_PAYLOAD="push-fallback.json"
KEYCHAIN_SERVICE="com.demo.resale"
KEYCHAIN_ACCOUNT="ucp-token"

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
# --check
# ---------------------------------------------------------------------------

if [[ "${1:-}" == "--check" ]]; then
cat <<'CHECK'
=============================================================
  P5 PREREQUISITES — APNs Push → Deep Link → Face ID → Transfer
=============================================================

1. BOOTED SIMULATOR / DEVICE REACHABLE
   Simulator:
       xcrun simctl list devices | grep -E "Booted"
   Expected: at least one device listed as (Booted).
   If none: ./run.sh (boots the Simulator and installs the app).

   Physical device:
       xcrun devicectl list devices
   Expected: the target device appears in the list.

2. APP INSTALLED ON TARGET
   Simulator:
       xcrun simctl listapps booted | grep com.pablo.WalletDemo
   Expected: one entry for the bundle ID.
   If missing: ./run.sh  (builds and installs on the booted Simulator).

   Physical device: build and install via:
       xcodebuild -scheme WalletDemo \
         -destination 'id=<UDID>' \
         -allowProvisioningUpdates build
       Then install with devicectl or Xcode.

3. push-fallback.json PRESENT (simctl path)
       test -f push-fallback.json && echo "OK" || echo "MISSING"
   Expected: OK
   The file must be in the repo root (where you run ./scripts/p5-verify.sh --simctl).

4. ENV VARS FOR REAL APNs PATH (real path only; simctl path skips this)
   Required env:
       APNS_DEVICE_TOKEN   — token printed by the app to Xcode console on registration
       APNS_TOPIC          — must be "com.pablo.WalletDemo"
       APNS_KEY_ID         — key ID for certs/apns.p8 (e.g. ABC123DEF4)
       APNS_TEAM_ID        — Apple Developer Team ID (e.g. XY1234ABCD)

   certs/apns.p8 must exist at that path relative to the repo root.

   Check current env:
       echo "APNS_DEVICE_TOKEN=${APNS_DEVICE_TOKEN:-<UNSET>}"
       echo "APNS_TOPIC=${APNS_TOPIC:-<UNSET>}"
       echo "APNS_KEY_ID=${APNS_KEY_ID:-<UNSET>}"
       echo "APNS_TEAM_ID=${APNS_TEAM_ID:-<UNSET>}"

   If unset: export them in the terminal where you run --real or start the server,
   e.g.:
       export APNS_DEVICE_TOKEN="<token from Xcode console>"
       export APNS_TOPIC="com.pablo.WalletDemo"
       export APNS_KEY_ID="<key id>"
       export APNS_TEAM_ID="<team id>"

   Device token: the app prints it on APNs registration. Open Xcode → run on device →
   search the console for "APNs device token:" (or the equivalent log message in the
   app's AppDelegate / registration callback).

5. MOCK SERVER RUNNING (real path; also needed for Step 6 order state check)
   The server reads APNS_* env at startup to know where to push.
   Confirm it is up:
       curl -s "$BASE_URL/orders/ord_demo_001" \
         -H "Authorization: Bearer demo-mock-token" | python3 -m json.tool
   Expected: JSON with "state" field (listed, buyerCommitted, etc.).
   If not running: ./scripts/p2-verify.sh --server  (start with APNS_* env set).

6. ORDER STATE ≥ buyerCommitted (required for Transfer screen routing)
   The deep link resaledemo://order/ord_demo_001/transfer routes to the
   Transfer screen only when the order state is buyerCommitted or later.
   If the order is in "listed" state, the app lands on the tracking screen instead.

   Check current state:
       curl -s -H "Authorization: Bearer demo-mock-token" \
         http://127.0.0.1:8000/orders/ord_demo_001 | python3 -m json.tool

   If state is "listed", advance it first:
       curl -s -X POST http://127.0.0.1:8000/admin/simulate-buyer | python3 -m json.tool
   (Or run: ./scripts/p2-verify.sh --simulate)

CHECK
  exit 0
fi

# ---------------------------------------------------------------------------
# --simctl
# ---------------------------------------------------------------------------

if [[ "${1:-}" == "--simctl" ]]; then
  if [[ ! -f "$PUSH_PAYLOAD" ]]; then
    echo "ERROR: $PUSH_PAYLOAD not found in current directory."
    echo "Run from the repo root, or confirm the file exists:"
    echo "    ls push-fallback.json"
    exit 1
  fi
  echo "==> simctl push: delivering C6 payload to booted Simulator"
  echo "    Bundle:  $BUNDLE_ID"
  echo "    Payload: $PUSH_PAYLOAD"
  echo "    Deep link in payload: $DEEP_LINK"
  echo
  xcrun simctl push booted "$BUNDLE_ID" "$PUSH_PAYLOAD"
  echo
  echo "Push delivered. Tap the notification banner in the Simulator to open:"
  echo "    $DEEP_LINK"
  echo
  echo "If no banner appears:"
  echo "  • Confirm the app is installed: xcrun simctl listapps booted | grep $BUNDLE_ID"
  echo "  • Confirm Focus / Do Not Disturb is OFF in the Simulator."
  echo "  • Confirm the Simulator is booted: xcrun simctl list devices | grep Booted"
  exit 0
fi

# ---------------------------------------------------------------------------
# --real
# ---------------------------------------------------------------------------

if [[ "${1:-}" == "--real" ]]; then
  echo "==> Real APNs push: firing POST /admin/simulate-buyer"
  echo "    The server will sign an ES256 JWT and deliver the C6 payload"
  echo "    over HTTP/2 to APNS_DEVICE_TOKEN=${APNS_DEVICE_TOKEN:-<UNSET>}"
  echo
  if [[ -z "${APNS_DEVICE_TOKEN:-}" ]]; then
    echo "ERROR: APNS_DEVICE_TOKEN is not set."
    echo "Export it in this shell, then re-run --real:"
    echo "    export APNS_DEVICE_TOKEN=\"<token from Xcode console>\""
    exit 1
  fi
  if [[ -z "${APNS_KEY_ID:-}" || -z "${APNS_TEAM_ID:-}" ]]; then
    echo "ERROR: APNS_KEY_ID and/or APNS_TEAM_ID are not set."
    echo "Export them, then re-run --real:"
    echo "    export APNS_KEY_ID=\"<key id>\""
    echo "    export APNS_TEAM_ID=\"<team id>\""
    exit 1
  fi
  echo "==> POST $BASE_URL/admin/simulate-buyer"
  curl -s -X POST "$BASE_URL/admin/simulate-buyer" | json_pretty
  echo
  echo "The server should have advanced order state → buyerCommitted and"
  echo "sent the APNs push to the registered device token."
  echo "Watch the server log for: APNs 200 / apns-id header confirmation."
  exit 0
fi

# ---------------------------------------------------------------------------
# No-arg: print the full numbered runbook
# ---------------------------------------------------------------------------

cat <<'RUNBOOK'
=============================================================
  P5 LIVE VERIFICATION RUNBOOK — UCP Resale Demo
  Transfer path: APNs push → deep link → Face ID → transfer
  Exit criterion: notification delivered → deep link opens
  Transfer screen → Face ID authorized → POST /orders/
  ord_demo_001/transfer succeeds → state "transferred" in
  both the server and the app's tracking screen.
=============================================================

PREREQUISITE CHECK
  Run first to confirm the booted Simulator / device, app install,
  push-fallback.json, env vars for the real path, and order state:

    ./scripts/p5-verify.sh --check

  Fix any missing prerequisite before proceeding.

--------------------------------------------------------------

STEP 1 — Build/run the app

    ./run.sh

    This builds, boots the Simulator, installs the app, and launches it.
    On a PHYSICAL DEVICE, build and install separately:
        xcodebuild -scheme WalletDemo \
          -destination 'id=<UDID>' \
          -allowProvisioningUpdates build
        Then install with devicectl or Xcode.
        NOTE: run.sh is Simulator-only.

    PHYSICAL DEVICE — copy the APNs device token:
      After launch, open the Xcode console (or Console.app filtered to
      com.pablo.WalletDemo) and look for the APNs registration log line,
      e.g. "APNs device token: <hex string>".
      Copy that token — you will export it as APNS_DEVICE_TOKEN.

--------------------------------------------------------------

STEP 2 — Start the mock API server (separate terminal, repo root)

    SIMULATOR PATH (no APNS_* env required):
        ./scripts/p2-verify.sh --server

    REAL APNs PATH (export env first, then start the server):
        export APNS_DEVICE_TOKEN="<token from Xcode console>"
        export APNS_TOPIC="com.pablo.WalletDemo"
        export APNS_KEY_ID="<key id>"
        export APNS_TEAM_ID="<team id>"
        ./scripts/p2-verify.sh --server

    The server reads APNS_* from the environment at startup. Starting it
    without those vars means --real will fire but the push will not be sent
    to the device (the server will log a missing-config error).

    Keep this terminal visible — you will watch its log in Steps 3 and 6.

--------------------------------------------------------------

STEP 3 — Advance order state to buyerCommitted (if not already)

    The deep link resaledemo://order/ord_demo_001/transfer routes to
    the Transfer screen ONLY when the order state is ≥ buyerCommitted.
    If the order is "listed", the app opens the tracking screen instead.

    Check current state:
        curl -s \
          -H "Authorization: Bearer demo-mock-token" \
          http://127.0.0.1:8000/orders/ord_demo_001 \
          | python3 -m json.tool

    If state is "listed", advance it:
        ./scripts/p2-verify.sh --simulate
    OR:
        curl -s -X POST http://127.0.0.1:8000/admin/simulate-buyer \
          | python3 -m json.tool

    Expected after advance: "state": "buyerCommitted"

--------------------------------------------------------------

STEP 4 — Deliver the push notification

    Choose ONE path:

    ── SIMULATOR PATH (no .p8 required) ──────────────────────
        ./scripts/p5-verify.sh --simctl

        This runs:
            xcrun simctl push booted com.pablo.WalletDemo push-fallback.json

        The C6 payload (push-fallback.json at repo root) is:
            {
              "aps": { "alert": { "title": "Buyer ready",
                                  "body": "… authorize the transfer." },
                       "sound": "default" },
              "type": "buyer_committed",
              "orderId": "ord_demo_001",
              "deepLink": "resaledemo://order/ord_demo_001/transfer"
            }

    ── REAL APNs PATH (requires certs/apns.p8 + APNS_* env) ─
        ./scripts/p5-verify.sh --real

        This fires POST /admin/simulate-buyer.
        The server signs an ES256 JWT using certs/apns.p8 + APNS_KEY_ID
        + APNS_TEAM_ID, then delivers the C6 payload over HTTP/2 to
        APNS_DEVICE_TOKEN with topic APNS_TOPIC.

        Watch the server log for APNs delivery confirmation.

--------------------------------------------------------------

STEP 5 — Tap the notification → verify deep link routing

    When the notification banner appears, tap it.

    EXPECTED: the OS opens:
        resaledemo://order/ord_demo_001/transfer

    and the app routes to the Transfer screen.

    Transfer screen precondition: order state must be ≥ buyerCommitted
    (confirmed in Step 3). If the state was "listed" when the push
    arrived, the app will open the order tracking screen instead —
    re-run Step 3 then re-deliver the push.

    If the banner does not appear (Simulator):
      • Check Focus / Do Not Disturb is OFF.
      • Confirm simctl output showed no error (Step 4).
      • Confirm the app is installed:
            xcrun simctl listapps booted | grep com.pablo.WalletDemo

--------------------------------------------------------------

STEP 6 — Authorize the transfer via Face ID

    On the Transfer screen, tap the "Authorize Transfer" action.
    The app presents a LAContext biometric prompt.

    SIMULATOR — Face ID setup (required before this step):
      1. In the Simulator menu: Features → Face ID → Enrolled
         (enroll once; persists until the Simulator is erased).
      2. When the Face ID prompt appears:
           • Features → Face ID → Matching Face   → simulates success
           • Features → Face ID → Non-matching Face → simulates failure
             (tests the error/retry path; the transfer should NOT proceed)

    PHYSICAL DEVICE:
      The system Face ID prompt appears automatically. Use the enrolled
      face to authorize. The app does NOT store biometrics — LAContext
      evaluates the policy and the OS handles the rest.

    EXPECTED on success:
      • LAContext evaluatePolicy returns success.
      • The app sets transferPending (app-local state).
      • The app fires POST /orders/ord_demo_001/transfer with the
        bearer token from Keychain (com.demo.resale / ucp-token),
        falling back to demo-mock-token if no Keychain entry is present.

    EXPECTED on failure (Non-matching Face or cancel):
      • The transfer does NOT proceed.
      • The app shows an error or returns to the Transfer screen.
      • No POST to /orders/ord_demo_001/transfer is sent.

--------------------------------------------------------------

STEP 7 — Confirm server reconciliation

    After a successful Face ID authorization, verify the transfer endpoint
    was called and the order reconciled to "transferred":

        curl -s \
          -H "Authorization: Bearer demo-mock-token" \
          http://127.0.0.1:8000/orders/ord_demo_001 \
          | python3 -m json.tool

    EXPECTED END STATE:
        "state": "transferred"

    Also confirm in the server log (terminal from Step 2):
        POST /orders/ord_demo_001/transfer   200

    If the state is still "buyerCommitted":
      • The POST was not sent — check that Face ID returned success
        (Step 6) and that no networking error occurred.
      • Watch the Xcode console or Console.app for network error logs.

    NOTE — Wallet pass swap is deferred to P6:
      The Wallet pass is NOT swapped in P5. The app's tracking screen
      will show "Transferred" but the Wallet pass remains as-is.
      Pass swap is part of the P6 scope.

--------------------------------------------------------------

STEP 8 — Confirm the app tracking screen shows Transferred

    Navigate to the order tracking screen in the app (it should update
    automatically within the next poll interval, ~2 s).

    EXPECTED: the tracking screen state label reads "Transferred"
    (or equivalent transferred state display).

    If it still shows buyerCommitted after 4 s:
      • Confirm the GET /orders/ord_demo_001 curl from Step 7 returned
        "transferred" — if it did, the poll is lagging; wait another cycle.
      • If the curl also shows buyerCommitted, the POST in Step 6 did
        not fire or the server did not advance state — re-check Step 6.

--------------------------------------------------------------

REFERENCE — Canonical values

    Base URL:            http://127.0.0.1:8000
    Order ID:            ord_demo_001
    Bundle ID:           com.pablo.WalletDemo
    Deep link:           resaledemo://order/ord_demo_001/transfer
    Push payload:        push-fallback.json  (repo root)
    Mock token:          demo-mock-token  (C5 fallback)
    Keychain service:    com.demo.resale
    Keychain account:    ucp-token
    Poll interval:       2 s
    APNs env vars:       APNS_DEVICE_TOKEN, APNS_TOPIC, APNS_KEY_ID, APNS_TEAM_ID
    APNs key path:       certs/apns.p8
    P6 note:             Wallet pass swap is deferred to P6 (not part of P5).

--------------------------------------------------------------
RUNBOOK
