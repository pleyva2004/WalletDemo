#!/usr/bin/env bash
# p3-verify.sh — P3 live verification runbook for the UCP resale demo.
#                Foundation Models on-device planner (Apple Intelligence).
#
# Usage:
#   ./scripts/p3-verify.sh              Print the full numbered runbook (read this first).
#   ./scripts/p3-verify.sh --check      Print Apple Intelligence prerequisites and
#                                        how to confirm the model is ready.
#   ./scripts/p3-verify.sh --fallback   Print the exact simctl relaunch command that
#                                        forces the canned fallback through the same UI/handoff.
#
# IMPORTANT: Foundation Models on-device generation requires Apple Intelligence
# hardware (a physical device, or an Apple Silicon Mac's Simulator, with Apple
# Intelligence enabled and the model downloaded). This script cannot run the model
# for you — it is the runbook YOU execute on qualifying hardware.

set -euo pipefail

BASE_URL="http://127.0.0.1:8000"
ORDER_ID="ord_demo_001"
TOKEN="demo-mock-token"
BUNDLE_ID="com.pablo.WalletDemo"

# ---------------------------------------------------------------------------
# --check
# ---------------------------------------------------------------------------

if [[ "${1:-}" == "--check" ]]; then
cat <<'CHECK'
=============================================================
  P3 APPLE INTELLIGENCE PREREQUISITES
=============================================================

HARDWARE REQUIREMENT
  Foundation Models runs on-device only. You need one of:
    • A physical iPhone/iPad with Apple Intelligence support
      (iPhone 15 Pro / Pro Max or later; iPad with M-series chip)
    • An Apple Silicon Mac running the iOS Simulator with
      Apple Intelligence enabled (M1 or later; macOS 15+ / Xcode 16+)

  x86 Macs, GitHub Actions runners, and non-AI simulators cannot
  run the planner model. The app's availability gate auto-falls
  back to the canned plan on those — no flag required.

HOW TO CONFIRM THE MODEL IS READY (Simulator)
  1. In the Simulator, open Settings → Apple Intelligence & Siri
  2. Confirm "Apple Intelligence" is toggled ON.
  3. If the toggle is absent, your Simulator runtime or host Mac
     does not meet the hardware requirement above.
  4. The model downloads automatically once enabled; a progress
     indicator appears in Settings → Apple Intelligence & Siri.
     Wait for it to complete before running the planner.

HOW TO CONFIRM THE MODEL IS READY (Physical Device)
  1. Settings → Apple Intelligence & Siri → toggle ON.
  2. Wait for "Apple Intelligence is On" (progress indicator clears).
  3. Ensure the device language/region is supported (English US at
     minimum; see Apple's region availability list).

MOCK SERVER (getComparablePrices tool needs /comps)
  The model calls getComparablePrices → GET /comps on the mock server.
  Confirm the server is running before launching:

    curl -s http://127.0.0.1:8000/comps | python3 -m json.tool

  Expected: 6 comparable prices clustered $138–$150.
  If the server is not running: ./scripts/p2-verify.sh --server

TOOL CONTRACTS
  getComparablePrices  →  GET /comps on http://127.0.0.1:8000
  getEligiblePlatforms →  reads fixtures (no server call)
  Expected platforms:     ticketmaster, stubhub, vividseats
CHECK
  exit 0
fi

# ---------------------------------------------------------------------------
# --fallback
# ---------------------------------------------------------------------------

if [[ "${1:-}" == "--fallback" ]]; then
cat <<'FALLBACK'
=============================================================
  P3 FORCED CANNED FALLBACK — simctl relaunch command
=============================================================

Run this to relaunch the booted Simulator with ForceCannedPlan=YES:

    xcrun simctl launch booted com.pablo.WalletDemo -ForceCannedPlan YES

UserDefaults key: ForceCannedPlan (bool)
Launch argument:  -ForceCannedPlan YES

This routes through the IDENTICAL SiriChatView UI and handoff
(POST /listings) but substitutes the canned SellPlan for the
generated one. Use it to:
  • Verify the UI/handoff path independent of AI hardware.
  • Confirm the "offline suggestion" badge/state in the plan card.
  • Regression-test listing submission on non-AI hardware.

XCODE SCHEME ALTERNATIVE
  In the scheme's Run → Arguments tab, add:  -ForceCannedPlan YES
  This persists across builds during development.

NOTE: On hardware WITHOUT Apple Intelligence, the availability gate
automatically selects the canned fallback — no flag required. The
flag is only for forcing the fallback on AI-capable hardware.
FALLBACK
  exit 0
fi

# ---------------------------------------------------------------------------
# No-arg: print the full numbered runbook
# ---------------------------------------------------------------------------

cat <<'RUNBOOK'
=============================================================
  P3 LIVE VERIFICATION RUNBOOK — UCP Resale Demo
  Foundation Models on-device planner (Apple Intelligence)
  Exit criterion: planner STREAMS a SellPlan into the plan card
  → price range within/near $138–150 → ranked platform names
  ⊆ {ticketmaster, stubhub, vividseats} → "List my ticket for
  resale" fires POST /listings with GENERATED values.
=============================================================

PREREQUISITE CHECK
  Run first to confirm hardware and model readiness:

    ./scripts/p3-verify.sh --check

  If the model is not ready, fix it before proceeding — the planner
  will silently fall back to the canned plan on non-AI hardware and
  the generated-values handoff check (Step 6) will not be meaningful.

--------------------------------------------------------------

STEP 1 — Start the mock API server (separate terminal, repo root)

    ./scripts/p2-verify.sh --server

    The server must be running because the model calls
    getComparablePrices → GET /comps during planning.

    Sanity check (new terminal):
        curl -s http://127.0.0.1:8000/comps | python3 -m json.tool
    Expected: 6 comp objects, prices clustered $138–$150.

--------------------------------------------------------------

STEP 2 — Launch the app

    Simulator (Apple Silicon Mac, AI enabled):
        ./run.sh
        App defaults to http://127.0.0.1:8000 — no env override needed.

    Physical device on the same LAN Wi-Fi:
        UCP_BASE_URL=http://<LAN_IP>:8000 xcodebuild \
          -scheme WalletDemo \
          -destination 'id=<UDID>' \
          -allowProvisioningUpdates \
          build
        Then install with devicectl or Xcode.
        NOTE: run.sh is Simulator-only.

--------------------------------------------------------------

STEP 3 — Navigate to the planner screen

    a. Open the Messages thread (MessagesThreadView).
    b. Tap "Ask Siri" → SiriChatView (the planner screen) appears.

--------------------------------------------------------------

STEP 4 — Trigger the Foundation Models planner

    The planner launches automatically when SiriChatView is shown.
    Watch the plan card in the chat view:

    EXPECTED — STREAMING:
      • The plan card appears and text STREAMS in token by token as
        the model generates the SellPlan.
      • Fields that populate:
          price range   — should sit within or near $138–$150
                          (the 6 comps the model fetched from /comps)
          platforms     — ranked list; names must be a subset of
                          {ticketmaster, stubhub, vividseats}
          rationale     — free-text explanation
          listing copy  — draft listing text

    SANITY CHECKS:
      • priceLow >= ~$130 and priceHigh <= ~$160 (comps are $138–$150;
        the model may add a small margin buffer).
      • Platform names match the fixture set exactly (the model reads
        getEligiblePlatforms which serves the fixed three names).
      • Text streams progressively — a flat/instant card means the
        availability gate fell back to the canned plan; see Fallback
        Diagnosis below.

    FALLBACK DIAGNOSIS:
      If the card appears instantly (no streaming) and shows
      "offline suggestion" or the badge, the availability gate
      selected the canned plan. This means:
        • Apple Intelligence is not enabled/ready on this device, OR
        • The model download is incomplete.
      Run --check to diagnose. On non-AI hardware this is expected.

--------------------------------------------------------------

STEP 5 — Verify the tool calls (server log)

    In the terminal running the mock server, confirm you see:

        GET /comps  200

    This confirms the model's getComparablePrices tool call reached
    the server. getEligiblePlatforms reads fixtures and makes no
    network call.

--------------------------------------------------------------

STEP 6 — Handoff: tap "List my ticket for resale"

    Tap the "List my ticket for resale" button in the plan card.

    EXPECTED: the app fires POST /listings with the GENERATED plan's
    values — NOT the canned fallback values.

    Verify the listing was submitted with generated values:

        curl -s \
          -H "Authorization: Bearer demo-mock-token" \
          http://127.0.0.1:8000/orders/ord_demo_001 \
          | python3 -m json.tool

    Confirm in the response:
      • platform  — matches plan.platforms.first.name (one of the three)
      • price     — falls within [priceLow, priceHigh] from the streamed plan
      • listingCopy — matches the generated listing text (or a substring)

    Also check the server log for:
        POST /listings  201

--------------------------------------------------------------

STEP 7 — Force canned fallback (same UI/handoff path)

    Relaunch with the fallback flag to verify the canned plan routes
    through the IDENTICAL UI and handoff:

        xcrun simctl launch booted com.pablo.WalletDemo -ForceCannedPlan YES

    Or run: ./scripts/p3-verify.sh --fallback  (prints the command)

    EXPECTED:
      • Plan card shows the canned/"offline suggestion" state.
      • Tapping "List my ticket for resale" still fires POST /listings
        with valid values (from the canned SellPlan).
      • Server log shows POST /listings 201.

    This confirms the fallback path is wired to the same handoff
    action — not a dead end.

--------------------------------------------------------------

REFERENCE — Canonical values

    Base URL:             http://127.0.0.1:8000
    Order ID:             ord_demo_001
    Mock token:           demo-mock-token
    Bundle ID:            com.pablo.WalletDemo
    Comp price range:     $138–$150 (6 fixtures)
    Eligible platforms:   ticketmaster, stubhub, vividseats
    ForceCannedPlan key:  UserDefaults bool "ForceCannedPlan"
                          Launch arg: -ForceCannedPlan YES

--------------------------------------------------------------
RUNBOOK
