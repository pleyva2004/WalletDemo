# UCP Resale Demo — Day-of Runbook

> **Rehearsals × 2 and the golden screen recording are the presenter's job — out of scope here.**
> This file is the on-day script only. Read it top-to-bottom before going live.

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

- [ ] Device on demo Wi-Fi; laptop on same network
- [ ] Server started: `./scripts/p2-verify.sh --server` (keep terminal visible)
- [ ] App launched and foregrounded on device / Simulator
- [ ] Debug **Reset demo** action performed → state = `owned`, Keychain cleared, pass = `ticket-owned.pkpass`
- [ ] Wallet shows the owned ticket (barcode visible, no "Listed" header)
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

**Timing: ~60–90 sec (stream duration)**

---

## THE SEAM

> **"Everything after this tap is live."**

*(C9 narration line — say this aloud before tapping.)*

---

## Step 3 — List the ticket → Wallet swaps owned → listed (~30 sec)

1. Tap **"List my ticket for resale"** (the pill / CTA on the plan card).
2. The app fires `POST /listings`.

**Expected outcome:**
- Server returns `201` with `{ "listingId": "lst_demo_001", "orderId": "ord_demo_001", "state": "listed" }`
- App transitions to the order-tracking screen; state label reads **Listed**
- Wallet pass swaps to `ticket-listed.pkpass`: "Status: Listed for resale" header appears, barcode still visible

**Timing: ~30 sec**

---

## Step 4 — Trigger the simulated buyer (~20 sec)

From the **laptop**, in a separate terminal:

```bash
curl -s -X POST http://127.0.0.1:8000/admin/simulate-buyer
```

**Expected outcome:**
- Server advances order `ord_demo_001`: `listed` → `buyerCommitted`
- APNs push (or `simctl` fallback) delivers the C6 notification to the device:
  - **Title:** "Buyer ready"
  - **Body:** "Your ticket has a committed buyer — authorize the transfer."
- Notification banner appears on the device within ~5 sec

**Timing: ~20 sec**

---

## Step 5 — Tap notification → Transfer screen → Face ID (~45 sec)

1. Tap the notification banner.
2. The OS opens `resaledemo://order/ord_demo_001/transfer`; the app routes to the Transfer screen (precondition: order state ≥ `buyerCommitted`).
3. Tap **"Authorize Transfer"**.
4. Face ID prompt appears. Authorize with enrolled face.

**Expected outcome:**
- Transfer screen loads cleanly (not the tracking screen — that means the deep link routed correctly)
- Face ID succeeds → app sets `transferPending` (local) and fires `POST /orders/ord_demo_001/transfer`
- Server returns `200`: `{ "state": "transferred" }`
- App tracking screen updates to **Transferred** within the ~2 sec poll interval
- Wallet swaps to `ticket-transferred.pkpass`: "Status: Transferred" header, barcode removed, strip dimmed

**Timing: ~45 sec**

---

## Step 6 — Send update to the friend (~30 sec)

1. On the transfer-complete screen, tap **"Send update"**.
2. `MFMessageComposeViewController` opens prefilled:
   - **To:** friend's phone from `demo-fixtures.json`
   - **Body:** interpolated message with event name and friend name
3. Dismiss the sheet (do **not** tap Send unless `friend.phone` has been updated to a real number in `demo-fixtures.json`).

**Expected outcome:**
- Compose sheet appears with correct recipient and body (no blank fields)
- No crash or "cannot send" error on a physical device with SIM

**Timing: ~30 sec**

---

## End-state confirmation

After Step 6, verify all of:

| Check | Expected |
|---|---|
| Server order state | `transferred` |
| App tracking screen | "Transferred" |
| Wallet pass | `ticket-transferred.pkpass` — "Status: Transferred", barcode absent, strip dimmed |
| Messages compose | Prefilled and dismissable |

Quick server confirm (laptop):
```bash
curl -s -H "Authorization: Bearer demo-mock-token" \
  http://127.0.0.1:8000/orders/ord_demo_001 | python3 -m json.tool
```

---

## Failure branches

| Symptom | Recovery |
|---|---|
| **Push not arriving** | In the app's debug menu, tap **Trigger transfer**. This feeds `resaledemo://order/ord_demo_001/transfer` through the same `DeepLinkRouter` as a real push. Important: `simulate-buyer` must have already been fired from the laptop (the server transition and the ≥ `buyerCommitted` precondition still apply). |
| **Foundation Models hiccup** (planner fails or hangs) | Quit and relaunch the app with the debug flag `-ForceCannedPlan YES`. The canned `SellPlan` flows through the identical plan card and the same seam handoff — the demo is indistinguishable from the live path from Step 3 onward. |
| **Anything else** (app state corrupted, server panic, pass mismatch) | (1) Restart the server: `./scripts/p2-verify.sh --server` — the server reseeds from `demo-fixtures.json` on boot, resetting all in-memory order state. (2) In the app's debug menu, tap **Reset demo** — clears Keychain, resets `ResaleState` → `owned`, reinstalls `ticket-owned.pkpass`. Then resume from the seam (Step 3). |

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
