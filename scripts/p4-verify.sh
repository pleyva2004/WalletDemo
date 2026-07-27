#!/usr/bin/env bash
# p4-verify.sh — P4 live verification runbook for the UCP resale demo.
#                Identity / OAuth linking via ASWebAuthenticationSession.
#
# Usage:
#   ./scripts/p4-verify.sh              Print the full numbered runbook (read this first).
#   ./scripts/p4-verify.sh --check      Print prerequisites: server running, URL scheme
#                                        registered, and how to watch server logs.
#
# IMPORTANT: ASWebAuthenticationSession requires an interactive presentation context
# (a real login sheet rendered by the OS). The sheet → consent → redirect loop CANNOT
# run in a sandbox, CI, or headless environment. This script is Pablo's runbook —
# execute it manually on the Simulator or a physical device.

set -euo pipefail

BASE_URL="http://127.0.0.1:8000"
ORDER_ID="ord_demo_001"
TOKEN="demo-mock-token"
REDIRECT_SCHEME="resaledemo"
REDIRECT_URI="resaledemo://oauth"
KEYCHAIN_SERVICE="com.demo.resale"
KEYCHAIN_ACCOUNT="ucp-token"

# ---------------------------------------------------------------------------
# --check
# ---------------------------------------------------------------------------

if [[ "${1:-}" == "--check" ]]; then
cat <<'CHECK'
=============================================================
  P4 PREREQUISITES — Identity / OAuth Linking
=============================================================

1. MOCK SERVER RUNNING
   The OAuth /authorize and /token endpoints live on the mock server.
   Confirm it is up before launching the app:

       curl -s http://127.0.0.1:8000/oauth/authorize \
         --get \
         --data-urlencode "response_type=code" \
         --data-urlencode "client_id=demo" \
         --data-urlencode "redirect_uri=resaledemo://oauth" \
         --data-urlencode "code_challenge=test" \
         --data-urlencode "code_challenge_method=S256" \
         -w "\nHTTP %{http_code}\n"

   Expected: HTTP 200 — branded consent HTML that JS-redirects (~1s) to resaledemo://oauth?code=…
   If the server is not running: ./scripts/p2-verify.sh --server

2. URL SCHEME REGISTERED
   The app must declare the custom URL scheme so the OS can redirect
   back after the consent page. Confirm it is in the Info.plist / project:

       grep -r "resaledemo" Sources/ project.yml 2>/dev/null || true

   Expected: at least one hit in project.yml (CFBundleURLSchemes entry).
   If missing, add it to the CFBundleURLTypes block in project.yml and
   rebuild with ./run.sh.

3. WATCHING SERVER LOGS
   Run the server in a dedicated terminal so you can read the access log
   in real time:

       ./scripts/p2-verify.sh --server

   Key lines to watch for during P4:
       POST /oauth/token   200   ← code exchange succeeded
       POST /link          200   ← linked state recorded server-side

   After linking, subsequent bearer requests (e.g. GET /orders/ord_demo_001)
   should carry the ISSUED token (not demo-mock-token). The server prints
   each request's Authorization header in debug mode; if it does not, add
   a logging middleware or watch with:

       # In the server terminal — filter bearer lines:
       # (the server logs include "Bearer <token>" in each line)

   After the C5 fallback proof (Step 7), confirm the token reverts to
   demo-mock-token in the next request's Authorization line.

CHECK
  exit 0
fi

# ---------------------------------------------------------------------------
# No-arg: print the full numbered runbook
# ---------------------------------------------------------------------------

cat <<'RUNBOOK'
=============================================================
  P4 LIVE VERIFICATION RUNBOOK — UCP Resale Demo
  Identity / OAuth linking via ASWebAuthenticationSession
  Exit criterion: "Link marketplace account" indicator flips
  to linked/checkmark → server receives ISSUED token on the
  next request → C5 fallback proven by Keychain teardown.
=============================================================

PREREQUISITE CHECK
  Run first to confirm the server is up, the URL scheme is registered,
  and you know where to watch server logs:

    ./scripts/p4-verify.sh --check

--------------------------------------------------------------

STEP 1 — Start the mock API server (separate terminal, repo root)

    ./scripts/p2-verify.sh --server

    The server provides both the OAuth authorize and token endpoints:
        GET  /oauth/authorize  → 200 HTML, JS-redirects to resaledemo://oauth?code=…
        POST /oauth/token      → { "access_token": "…", … }
        POST /link             → records linked state server-side

    Keep this terminal visible — you will watch its log lines in
    Steps 5 and 7.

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
        NOTE: run.sh is Simulator-only.

--------------------------------------------------------------

STEP 3 — Navigate to the "Link marketplace account" entry point

    a. Open the Messages thread (MessagesThreadView).
    b. Tap "Ask Siri" → the Siri planner screen (SiriChatView) appears.
    c. Locate the "Link marketplace account" control in the top bar
       of SiriChatView. It should show an unlinked/chain indicator
       (no checkmark) on first launch.

--------------------------------------------------------------

STEP 4 — Trigger the ASWebAuthenticationSession sheet

    Tap "Link marketplace account".

    EXPECTED:
      • The OS presents a branded ASWebAuthenticationSession sheet
        overlaying the app (Safari View Controller chrome at the top).
      • The sheet loads the marketplace consent page served by the
        mock server at:
            http://127.0.0.1:8000/oauth/authorize?…
      • After ~1 second the branded consent page auto-approves via an
        embedded JS redirect (window.location) to:
            resaledemo://oauth?code=<authorization_code>
      • The OS intercepts the redirect scheme (resaledemo://), dismisses
        the sheet automatically, and hands the code back to the app.

    If the sheet does not appear:
      • Confirm ASWebAuthenticationSession has a presentation context
        wired (the callback receives the current window scene).
      • Confirm the URL scheme is registered (--check step 2).

    If the sheet appears but does not auto-approve:
      • Confirm the mock server's /oauth/authorize handler issues the
        redirect without requiring manual interaction.
      • The server log should show: GET /oauth/authorize 200

--------------------------------------------------------------

STEP 5 — Confirm code exchange, Keychain write, and linked indicator

    After the sheet dismisses, the app performs the PKCE exchange:

        POST http://127.0.0.1:8000/oauth/token
          Body: grant_type=authorization_code
                code=<code from redirect>
                code_verifier=<PKCE verifier>
                redirect_uri=resaledemo://oauth

    Then stores the issued bearer token in the Keychain:
        Service:  com.demo.resale
        Account:  ucp-token
        Value:    <issued token from /oauth/token response>

    Then calls POST /link to record the linked state server-side.

    EXPECTED in the app UI:
      • The "Link marketplace account" indicator in the top bar
        flips to a linked/checkmark state.

    EXPECTED in the server log (watch the terminal from Step 1):
        GET  /oauth/authorize  200
        POST /oauth/token      200
        POST /link             200

    EXPECTED on the NEXT request the app fires (e.g. creating a
    listing, or fetching GET /orders/ord_demo_001 manually):

        curl -s \
          -H "Authorization: Bearer <issued_token>" \
          http://127.0.0.1:8000/orders/ord_demo_001 \
          | python3 -m json.tool

      The server log line for this request should carry the ISSUED
      token — NOT "demo-mock-token". This proves the Keychain write
      and read path are both live.

    If the app logs tokens at debug level (check Xcode console or
    Console.app filtered to the bundle ID), you will see the token
    value there too.

--------------------------------------------------------------

STEP 6 — Fire a follow-on request to confirm the issued token

    Trigger any server-bound action in the app (e.g. navigate to the
    order tracking screen, or tap "List my ticket for resale" if not
    yet listed).

    Watch the server terminal. Confirm the Authorization header in the
    server's log line reads:

        Bearer <issued_token>   ← NOT "Bearer demo-mock-token"

    If it still shows demo-mock-token:
      • The Keychain read in the app's token-injection layer is not
        finding the stored entry.
      • Confirm the service/account constants in the app match exactly:
            Service:  com.demo.resale
            Account:  ucp-token

--------------------------------------------------------------

STEP 7 — Teardown / C5 fallback proof

    This step proves the C5 fallback (demo-mock-token) is live and
    that the app degrades cleanly when no Keychain token is present.

    a. Use the app's unlink / debug action to DELETE the Keychain entry:
         Service:  com.demo.resale
         Account:  ucp-token
       (The "Link marketplace account" indicator should flip back to
        the unlinked state after the delete.)

    b. Trigger another server-bound request from the app (same action
       as Step 6 — navigate to order tracking, or fire a listing).

    c. In the server terminal, confirm the Authorization header reverts:

        Bearer demo-mock-token   ← C5 fallback confirmed

    EXPECTED server log line:
        GET /orders/ord_demo_001  200   (or whichever endpoint was hit)
        Authorization: Bearer demo-mock-token

    This proves:
      1. The Keychain delete path is wired correctly.
      2. The token-injection layer falls back to the hardcoded
         demo-mock-token constant when no Keychain entry exists.
      3. The C5 fallback is never removed — it is the floor.

--------------------------------------------------------------

REFERENCE — Canonical values

    Base URL:            http://127.0.0.1:8000
    Order ID:            ord_demo_001
    Redirect scheme:     resaledemo
    Redirect URI:        resaledemo://oauth
    Keychain service:    com.demo.resale
    Keychain account:    ucp-token
    C5 mock token:       demo-mock-token  (fallback; never removed)
    OAuth endpoints:     GET  /oauth/authorize
                         POST /oauth/token
                         POST /link

--------------------------------------------------------------
RUNBOOK
