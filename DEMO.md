# UCP Resale Demo — Day-of Runbook (V1)

> **Rehearsals × 2 and the golden screen recording are the presenter's job — out of scope here.**
> This file is the on-day script only. Read it top-to-bottom before going live.
>
> **V1 scope:** credential-free, Simulator-primary. No cert, no device, no `.p8`, no real SMS.

---

## Pre-demo checklist

Complete **before** anyone enters the room.

---

## Step 0 — Preflight (~3 min)

Run the automated checks:

```bash
./scripts/demo-preflight.sh
```

**Expected outcome:** all checks green. Fix anything red before proceeding.

Manual checklist (confirm each by eye):

- [ ] Simulator booted (`xcrun simctl list devices | grep Booted`)
- [ ] Laptop on demo Wi-Fi; server reachable at `http://127.0.0.1:8000`
- [ ] Server started: `./scripts/p2-verify.sh --server` (keep terminal visible)
- [ ] App launched and foregrounded in the Simulator
- [ ] Debug **Reset demo** action performed → state = `owned`, Keychain cleared, pass = `ticket-owned.pkpass`
- [ ] Screen brightness max, Do Not Disturb off

**Timing: 3 min**

---

## The demo sequence (~6–8 min total)

---

## Step 1 — Open the mock Messages thread (~30 sec)

1. In the app, open the mock Messages thread (MessagesThreadView).
2. Scroll to show the existing conversation with the friend.

**Expected outcome:** Messages UI visible, thread with the friend's name shown, no loading state.

**Timing: ~30 sec**

---

## Step 2 — Ask Siri → planner streams the SellPlan (~90 sec)

1. Tap **"Ask Siri"** in the thread.
2. The Siri planner screen (SiriChatView) appears and begins streaming.
3. Foundation Models queries `/comps` (6 comparable sales), generates a `SellPlan`, and renders it into the plan card.

**Expected outcome:**
- Plan card shows a price range grounded in the 6 comps (e.g. `$138–$155`)
- Ranked platforms list visible (StubHub, Ticketmaster, VividSeats or per fixtures)
- Rationale text streamed in
- No spinner or error state

**Fallback — Foundation Models hiccup** (planner fails or hangs): quit and relaunch with `-ForceCannedPlan YES`. The canned `SellPlan` flows through the identical plan card and the same seam handoff — the demo is indistinguishable from the live path from Step 3 onward.

**Timing: ~60–90 sec (stream duration)**

---

## THE SEAM

> **"Everything after this tap is live."**

*(C9 narration line — say this aloud before tapping.)*

---

## Step 3 — List the ticket → DemoEventBanner shows swap (~30 sec)

1. Tap **"List my ticket for resale"** (the pill / CTA on the plan card).
2. The app fires `POST /listings`.

**Expected outcome:**
- Server returns `201` with `{ "listingId": "lst_demo_001", "orderId": "ord_demo_001", "state": "listed" }`
- App transitions to the order-tracking screen; state label reads **Listed**
- **DemoEventBanner** shows: `Wallet: swap → ticket-listed` (confirms pass swap seam — no real Wallet render on the Simulator)

**Timing: ~30 sec**

---

## Step 4 — Trigger the simulated buyer (~20 sec)

From the **laptop**, in a separate terminal, run the single buyer-ready script:

```bash
./scripts/demo-buyer-ready.sh
```

This chains `POST /admin/simulate-buyer` then `xcrun simctl push booted com.pablo.WalletDemo push-fallback.json`, and fails loudly if either half fails.

**Expected outcome:**
- Server advances order `ord_demo_001`: `listed` → `buyerCommitted`
- Push payload delivers the C6 notification to the Simulator:
  - **Title:** "Buyer ready"
  - **Body:** "Your ticket has a committed buyer — authorize the transfer."
- Notification banner appears in the Simulator within ~5 sec

**Timing: ~20 sec**

---

## Step 5 — Tap notification → Transfer screen → authorize (~45 sec)

1. Tap the notification banner.
2. The OS opens `resaledemo://order/ord_demo_001/transfer`; the app routes to the Transfer screen (precondition: order state ≥ `buyerCommitted`).
3. Tap **"Authorize Transfer"**.

> "the marketplace re-issues to the buyer; my device's job ends at authorized release."

**Expected outcome:**
- Transfer screen loads cleanly (not the tracking screen — that means the deep link routed correctly)
- App sets `transferPending` (local) and fires `POST /orders/ord_demo_001/transfer`
- Server returns `200`: `{ "state": "transferred" }`
- App tracking screen updates to **Transferred** within the ~2 sec poll interval
- **DemoEventBanner** shows: `Wallet: swap → ticket-transferred` (confirms second pass swap seam)

**Timing: ~45 sec**

---

## Step 6 — Send update to the friend (~30 sec)

1. On the transfer-complete screen, tap **"Send update"**.

**Expected outcome:**
- **DemoEventBanner** shows: `Messages: would compose to {friend name}` (`canSendText` is false on the Simulator — this is how the compose step is made visible in V1; no SMS is sent)
- No crash or unhandled error state

**Timing: ~30 sec**

---

## End-state confirmation

After Step 6, verify all of:

| Check | Expected |
|---|---|
| Server order state | `transferred` |
| App tracking screen | "Transferred" |
| DemoEventBanner (pass swap 1) | `Wallet: swap → ticket-listed` |
| DemoEventBanner (pass swap 2) | `Wallet: swap → ticket-transferred` |
| DemoEventBanner (compose) | `Messages: would compose to {friend name}` |

Quick server confirm (laptop):
```bash
curl -s -H "Authorization: Bearer demo-mock-token" \
  http://127.0.0.1:8000/orders/ord_demo_001 | python3 -m json.tool
```

---

## V1 / V2 boundary

**V1** demonstrates the full seam-complete flow credential-free on the Simulator with log-only surfacing via DemoEventBanner. No cert, no device, no `.p8`, no real SMS required.

**V2** (out of scope for this cut) restores exactly three things:
1. Wallet-rendered pass swaps via signed passes
2. Real APNs transport
3. An actually-sent text

---

## Failure branches

| Symptom | Recovery |
|---|---|
| **`demo-buyer-ready.sh` fails** (either half) | The script prints which step failed. Re-run after fixing (server not running, or Simulator not booted). |
| **Push not arriving** | In the app's debug menu, tap **Trigger transfer**. This feeds `resaledemo://order/ord_demo_001/transfer` through the same `DeepLinkRouter` as a real push. `simulate-buyer` must have already been fired (the server `≥ buyerCommitted` precondition still applies). **Use this path only if the push doesn't arrive.** |
| **Foundation Models hiccup** (planner fails or hangs) | Quit and relaunch with `-ForceCannedPlan YES`. The canned `SellPlan` flows through the identical plan card and same seam handoff — indistinguishable from Step 3 onward. |
| **Anything else** (app state corrupted, server panic, pass mismatch) | (1) Restart the server: `./scripts/p2-verify.sh --server` — reseeds from `demo-fixtures.json` on boot, resetting all in-memory order state. (2) In the app's debug menu, tap **Reset demo** — clears Keychain, resets `ResaleState` → `owned`, reinstalls `ticket-owned.pkpass`. Resume from the seam (Step 3). |

---

## Reference values

| Key | Value |
|---|---|
| Base URL | `http://127.0.0.1:8000` |
| Order ID | `ord_demo_001` |
| Listing ID | `lst_demo_001` |
| Ticket ID | `tkt_demo_001` |
| Mock token | `demo-mock-token` |
| Deep link | `resaledemo://order/ord_demo_001/transfer` |
| Push payload fallback | `push-fallback.json` (repo root) |
| Poll interval | 2 s |
| Keychain | service `com.demo.resale` / account `ucp-token` |
| Pass variants | `passes/ticket-{owned,listed,transferred}.pkpass` |
