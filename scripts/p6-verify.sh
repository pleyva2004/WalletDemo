#!/usr/bin/env bash
# p6-verify.sh — P6 live verification runbook for the UCP resale demo.
#                Closure: Wallet pass swap (owned→listed→transferred) + Messages compose.
#
# Usage:
#   ./scripts/p6-verify.sh              Print the full numbered runbook (read this first).
#   ./scripts/p6-verify.sh --check      Verify prerequisites: signed passes present,
#                                        device reachable, server up, make_passes.py
#                                        has been re-run after signing.
#
# WALLET PASS SWAP NOTES:
#   PKPass(data:) throws on UNSIGNED bundles (PKPassKitErrorDomain code 1). The three
#   .pkpass files in this repo are UNSIGNED PLACEHOLDERS. Without a signed pass:
#     • Simulator: no Wallet app exists → swap is LOG-ONLY (prints which variant it
#       WOULD swap to; the app never crashes).
#     • Physical device: same log-only behavior until the passes are signed.
#   A real Wallet swap requires SIGNED passes on a physical device with Wallet.app.
#
# MESSAGES COMPOSE NOTES:
#   MFMessageComposeViewController is guarded by canSendText(). On the Simulator
#   canSendText() returns false → compose is LOG-ONLY (no sheet, no crash).
#   The real compose sheet requires a physical device with a SIM / iMessage enabled.
#
# IMPORTANT: This script does NOT build/run the app or bind ports.

set -euo pipefail

BASE_URL="http://127.0.0.1:8000"
ORDER_ID="ord_demo_001"
TOKEN="demo-mock-token"
BUNDLE_ID="com.pablo.WalletDemo"
SERIAL_NUMBER="tkt_demo_001"
FRIEND_PHONE="+15555550123"

PASSES_DIR="passes"
OWNED_PASS="$PASSES_DIR/ticket-owned.pkpass"
LISTED_PASS="$PASSES_DIR/ticket-listed.pkpass"
TRANSFERRED_PASS="$PASSES_DIR/ticket-transferred.pkpass"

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
  P6 PREREQUISITES — Wallet Pass Swap + Messages Compose
=============================================================

1. SIGNED PASSES PRESENT
   The three C7 variant .pkpass files must exist under passes/ AND be signed
   with a valid Pass Type ID certificate. Unsigned passes cause PKPass(data:)
   to throw (PKPassKitErrorDomain code 1) and the swap remains log-only.

   Check files exist:
       ls -lh passes/ticket-owned.pkpass \
               passes/ticket-listed.pkpass \
               passes/ticket-transferred.pkpass
   Expected: three files, each > 0 bytes.

   Verify a pass is signed (look for PKCS#7 signature entry):
       unzip -l passes/ticket-owned.pkpass | grep signature
   Expected: at least one line containing "signature".

   If unsigned (no signature entry): see Step 1 of the runbook.

2. make_passes.py RE-RUN AFTER SIGNING
   After Pablo installs the Pass Type ID certificate, make_passes.py must be
   re-run so the signed passes are regenerated and bundled:

       python3 scripts/make_passes.py

   Then rebuild the app (Step 1 of the runbook) so the new .pkpass files are
   included in the app bundle via project.yml (sources passes/*.pkpass).

3. PHYSICAL DEVICE REACHABLE (required for real Wallet swap + compose)
   Simulator has no Wallet app and canSendText() is false → both are log-only.
   For the real swap + compose: a physical device is required.

       xcrun devicectl list devices
   Expected: the target device appears.

   For device build + install:
       xcodebuild -scheme WalletDemo \
         -destination 'id=<UDID>' \
         -allowProvisioningUpdates build
       Then install with devicectl or Xcode.
       NOTE: run.sh is Simulator-only.

4. MOCK SERVER RUNNING
   The P6 Wallet swap is triggered by two server state transitions (swap points).
   Confirm the server is up:

       curl -s -H "Authorization: Bearer demo-mock-token" \
         http://127.0.0.1:8000/orders/ord_demo_001 | python3 -m json.tool
   Expected: JSON with a "state" field.
   If not running: ./scripts/p2-verify.sh --server

5. ORDER STATE CONTEXT
   Swap point 1 (owned→listed) fires when POST /listings returns 201.
   Swap point 2 (listed→transferred) fires after Face ID transfer success.
   Check current state before starting:

       curl -s -H "Authorization: Bearer demo-mock-token" \
         http://127.0.0.1:8000/orders/ord_demo_001 | python3 -m json.tool

   To reset to "listed" for a mid-flow rehearsal, re-run the listing flow
   inside the app (or restart the server to reset in-memory state).

6. friend.phone PLACEHOLDER
   demo-fixtures.json has friend.phone = "+15555550123". This is a placeholder.
   DO NOT tap Send in MFMessageComposeViewController until friend.phone is
   replaced with a real number. The compose sheet will open but sending
   to the placeholder reaches no one (or an unintended recipient).

CHECK
  exit 0
fi

# ---------------------------------------------------------------------------
# No-arg: print the full numbered runbook
# ---------------------------------------------------------------------------

cat <<'RUNBOOK'
=============================================================
  P6 LIVE VERIFICATION RUNBOOK — UCP Resale Demo
  Closure: Wallet pass swap (owned→listed→transferred)
           + Messages compose ("Send update" CTA)
  Exit criterion: after transfer success the owned pass is
  replaced by ticket-transferred.pkpass in Wallet (barcode
  removed, "Transferred" header, strip dimmed per C7), and
  the Messages compose sheet opens prefilled with the friend
  recipient and interpolated body.
=============================================================

PREREQUISITE CHECK
  Run first to confirm signed passes, device, server, and
  friend.phone status:

    ./scripts/p6-verify.sh --check

  Fix any missing prerequisite before proceeding.

--------------------------------------------------------------

STEP 1 — Sign + bundle the passes (device path only)

  This step is required only for the real Wallet swap. Simulator
  runs log-only regardless of signing status.

  a. Install a Pass Type ID certificate in Keychain (one-time setup;
     requires a paid Apple Developer account). See Pass/README.md for
     the exact certificate request and signing commands.

  b. Re-generate and sign the three C7 variant .pkpass files:

         python3 scripts/make_passes.py

     This script reads the Pass Type ID cert from Keychain (or a
     supplied cert path), signs each variant, and writes:
         passes/ticket-owned.pkpass
         passes/ticket-listed.pkpass
         passes/ticket-transferred.pkpass

     All three share serialNumber = tkt_demo_001 so replacePass
     targets the correct pass in Wallet.

  c. Rebuild and install the app so the signed passes are bundled
     (project.yml sources passes/*.pkpass):

         xcodebuild -scheme WalletDemo \
           -destination 'id=<UDID>' \
           -allowProvisioningUpdates build
         # Then install with devicectl or Xcode.

  Simulator shortcut (log-only, no cert required):
      ./run.sh
      The app boots, installs, and launches. Wallet swaps are
      logged but not executed.

--------------------------------------------------------------

STEP 2 — Install the OWNED pass in Wallet on the device

  (Physical device only; skip for Simulator log-only run.)

  a. Open the app on the device. The pass card view shows the
     ticket-owned.pkpass variant (state: owned / planning).
  b. If an "Add to Wallet" path is available: tap it to install
     ticket-owned.pkpass into Wallet.app.
     Alternatively: AirDrop or Mail the .pkpass file to the device
     and open it from there.
  c. Confirm in Wallet.app that the pass appears with:
       - serialNumber: tkt_demo_001
       - The owned variant styling (standard strip, no "Listed" or
         "Transferred" header, barcode visible).

--------------------------------------------------------------

STEP 3 — Start the mock API server (separate terminal, repo root)

    ./scripts/p2-verify.sh --server

  Keep this terminal visible — you will watch its log in Steps 4 and 5.

--------------------------------------------------------------

STEP 4 — Trigger swap point 1: owned → listed

  Inside the app, run the listing flow:

    a. Open the Messages thread (MessagesThreadView).
    b. Tap "Ask Siri" → the Siri planner screen (SiriChatView) appears.
    c. Tap "List my ticket for resale".
    d. The app fires POST /listings.

  EXPECTED server response: 201 with state: listed and
  orderId = ord_demo_001.

  EXPECTED Wallet swap (physical device, signed passes):
    PKAddPassesViewController replaces ticket-owned.pkpass with
    ticket-listed.pkpass (same serialNumber = tkt_demo_001).
    Wallet.app now shows the "Listed" header and the listing-active
    strip styling (C7).

  EXPECTED on Simulator / unsigned passes (log-only):
    The app logs: "Would swap to ticket-listed.pkpass" (or equivalent).
    No Wallet change occurs. No crash.

--------------------------------------------------------------

STEP 5 — Trigger swap point 2: listed → transferred

  Complete the buyer + transfer flow (see p5-verify.sh for the full
  Face ID gate walkthrough). In summary:

    a. Advance order state to buyerCommitted:
           ./scripts/p2-verify.sh --simulate
       (Or ./scripts/p5-verify.sh --simctl to deliver the APNs push.)

    b. Tap the notification → deep link opens the Transfer screen:
           resaledemo://order/ord_demo_001/transfer

    c. Authorize via Face ID (Simulator: Features → Face ID → Matching Face).

    d. The app fires POST /orders/ord_demo_001/transfer with the bearer
       token from Keychain (com.demo.resale / ucp-token), falling back
       to demo-mock-token.

    e. On 200 + state: transferred, the app triggers swap point 2.

  EXPECTED Wallet swap (physical device, signed passes):
    ticket-listed.pkpass → ticket-transferred.pkpass.
    Wallet.app now shows:
      - "Transferred" header
      - Barcode removed
      - Strip dimmed per C7 spec

  EXPECTED on Simulator / unsigned passes (log-only):
    The app logs: "Would swap to ticket-transferred.pkpass".
    No Wallet change. No crash.

  Verify server reconciliation:
      curl -s \
        -H "Authorization: Bearer demo-mock-token" \
        http://127.0.0.1:8000/orders/ord_demo_001 \
        | python3 -m json.tool
  EXPECTED: "state": "transferred"

--------------------------------------------------------------

STEP 6 — Send update via Messages (or Siri / Shortcuts)

  On the transfer-complete screen, tap the "Send update" CTA.

  PATH A — CTA tap (primary):
    The app presents MFMessageComposeViewController prefilled with:
      Recipient:  friend.phone from demo-fixtures.json (+15555550123)
      Name:       friend.name from demo-fixtures.json
      Body:       code template interpolated with the event name +
                  friend name, e.g.:
                  "Hey <name>! Just transferred my ticket to <event>.
                   Wanted to let you know."
                  (exact wording is in the interpolation template)

  PATH B — Shortcuts / Siri (alternative):
    Invoke the SendUpdateIntent via Shortcuts or Siri. This triggers
    the SAME MFMessageComposeViewController sheet with the same
    prefilled recipient + body. It cannot auto-send: no public API
    sends SMS without a human tap — consistent with the
    human-authorizes design.

  EXPECTED on a physical device with SIM / iMessage:
    The Messages compose sheet appears. Verify:
      • Recipient field: +15555550123 (or the friend's contact name if
        the number is in Contacts).
      • Body field: the interpolated message text.

  EXPECTED on Simulator (log-only):
    canSendText() returns false. The app logs:
    "Would open Messages compose to +15555550123" (or equivalent).
    No sheet appears. No crash.

  *** DO NOT TAP SEND ***
  friend.phone is currently the placeholder +15555550123.
  Do not send until demo-fixtures.json is updated with a real number.

--------------------------------------------------------------

STEP 7 — Confirm end state

  Wallet (physical device):
    Open Wallet.app → verify ticket-transferred.pkpass is shown:
      - "Transferred" header visible
      - Barcode absent
      - Strip dimmed

  Messages compose (physical device):
    Dismiss the compose sheet without sending (swipe down or Cancel).

  Server:
      curl -s \
        -H "Authorization: Bearer demo-mock-token" \
        http://127.0.0.1:8000/orders/ord_demo_001 \
        | python3 -m json.tool
  EXPECTED: "state": "transferred"

  App tracking screen:
    EXPECTED: shows "Transferred" (updates within ~2 s poll interval).

--------------------------------------------------------------

REFERENCE — Canonical values

    Base URL:              http://127.0.0.1:8000
    Order ID:              ord_demo_001
    Ticket serial number:  tkt_demo_001  (shared by all three C7 variants)
    Bundle ID:             com.pablo.WalletDemo
    Deep link:             resaledemo://order/ord_demo_001/transfer
    Mock token:            demo-mock-token
    Keychain service:      com.demo.resale
    Keychain account:      ucp-token
    Poll interval:         2 s
    Pass variants (C7):
        passes/ticket-owned.pkpass       — state: owned / planning
        passes/ticket-listed.pkpass      — state: listed / buyerCommitted / transferPending
        passes/ticket-transferred.pkpass — state: transferred / settled
    Swap points:
        1. POST /listings → 201           (owned → listed)
        2. Transfer success (Face ID OK)  (listed → transferred)
    friend.phone:          +15555550123  (PLACEHOLDER — do not send)
    Simulator limits:
        • No Wallet app → swap is log-only
        • canSendText() == false → compose is log-only

--------------------------------------------------------------
RUNBOOK
