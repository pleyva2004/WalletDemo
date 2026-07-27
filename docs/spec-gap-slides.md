# Spec-gap slides — UCP resale demo

Two slide outlines surfacing the UCP extensions the demo requires.
Each follows: Problem → What the demo shows today → Proposed primitive.

---

## Slide 1 — Session re-entry

### Problem

When a merchant-side event fires (buyer commits to a purchase), there is no UCP
primitive to resume or notify an in-progress assistant session. The orchestrator
that opened the conversation has no subscription handle; it cannot be woken by
server state changes. The seller has already left the planning context, so Siri
has no thread to pull.

### What the demo shows today (the workaround)

- The app polls `GET /orders/{id}` every ~2 s while the order is in `listed`
  state (see C2, P2 order-tracking screen).
- State transitions are observed by the polling loop, not pushed to the
  assistant layer.
- A manual admin trigger — `POST /admin/simulate-buyer` — flips the order to
  `buyerCommitted` and fires an APNs push directly to the app (C6). This is the
  live-demo trigger fired from a laptop.
- The "resume" is a push notification deep-linking to
  `resaledemo://order/{id}/transfer` — the app wakes, not Siri.
- **Explicitly labeled on screen:** gap #1 in the step 5 narration card.

### Proposed primitive — event-subscription object

An `OrderSubscription` object an orchestrator creates once per order and holds
across the conversation's lifetime. The server pushes state transitions to the
subscriber rather than requiring the client to poll.

**Rough shape:**

```json
{
  "subscriptionId": "sub_…",
  "orderId": "ord_…",
  "subscriberType": "assistant-session",
  "endpoint": {
    "type": "assistant-wakeup",
    "sessionRef": "…"       // opaque handle to the originating session
  },
  "watchStates": ["buyerCommitted", "transferred", "settled"],
  "createdAt": "…",
  "expiresAt": "…"          // TTL; auto-cancelled after order terminal state
}
```

**Lifecycle:**
1. Created at `POST /listings` alongside the order (or explicitly by the
   orchestrator at any time).
2. Server transitions order state → evaluates `watchStates` → delivers a
   structured event to `endpoint.sessionRef`, resuming the assistant session
   with the new state in context.
3. App no longer needs the 2 s poll; the `simulate-buyer` admin trigger becomes
   a real buyer checkout event, and its push goes through the subscription
   rather than a side-channel APNs payload.
4. Subscription auto-terminates on order terminal state or TTL expiry.

**What it replaces:**
- The `GET /orders/{id}` polling loop.
- The `POST /admin/simulate-buyer` manual trigger as a demo artifact.
- The push notification deep-link as the only wakeup path (it becomes a
  fallback for non-assistant surfaces, not the primary path).

---

## Slide 2 — Disbursement

### Problem

UCP tracks ownership transfer end-to-end (listing → buyer commit → transfer),
but the seller payout leg has no primitive. After the order reaches
`transferred`, where the value goes and how it reaches the seller is entirely
out-of-band. There is no object in the spec that models the payout, its state,
or its terminal destination (e.g. Wallet). The "settled" state is an assertion
with no backing model.

### What the demo shows today (the workaround)

- `POST /admin/simulate-settlement` is an admin-only mock endpoint that
  mechanically flips `transferred → settled` (C1 state machine, C2 API table).
- There is no disbursement amount, timeline, or destination in the response.
- The Wallet balance update that should conclude the flow is hand-waved; the
  demo shows the pass voiding (C7 `ticket-transferred.pkpass`) but does not
  show value arriving anywhere.
- **Explicitly labeled on screen:** gap #2 in the step 5 narration card and in
  the `simulate-settlement` endpoint name itself.

### Proposed primitive — disbursement object terminating at Wallet

A `Disbursement` object mirroring the order object, owning the payout leg.
Consistent with the existing UCP convention that arrows end at Wallet, not
at Siri or the app.

**Rough shape:**

```json
{
  "disbursementId": "dsb_…",
  "orderId": "ord_…",
  "amount": 145.00,
  "currency": "USD",
  "state": "pending | processing | credited | failed",
  "destination": {
    "type": "wallet-account",
    "walletId": "…"         // platform-issued Wallet account ref
  },
  "initiatedAt": "…",
  "settledAt": "…",         // null until credited
  "failureReason": null
}
```

**States and transitions:**

| From | To | Trigger |
|---|---|---|
| — | `pending` | `POST /orders/{id}/transfer` → 200 (auto-created) |
| `pending` | `processing` | platform routes funds |
| `processing` | `credited` | value lands in destination Wallet account |
| `processing` | `failed` | platform error; `failureReason` populated |

**What it replaces:**
- `POST /admin/simulate-settlement` (a named mock with no model behind it).
- The implicit hand-wave between `transferred` and the seller seeing money.
- Enables a real `GET /disbursements/{id}` poll or subscription (using the same
  `OrderSubscription` shape from slide 1) so the app can show a "Payment on its
  way" state and a "Credited to Wallet" terminal screen — closing the loop the
  demo currently leaves open.
