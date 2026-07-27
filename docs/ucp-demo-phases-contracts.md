# UCP resale demo — phases & contracts

Companion to `ucp-resale-demo-build-plan.md`. Rule of the document: contracts are frozen at the end of P0; any change after that requires editing this file first and bumping its version. Phases build against contracts, never against each other's internals.

Dependency spine:

```
P0 ──► P1 ──► { P2 ∥ P3 ∥ P4 } ──► P5 ──► P6 ──► P7
                 (parallel)
```

P5 depends only on P2. P3 and P4 can land in any order; each hands off through a contract (C4, C5), not through code coupling.

---

# Phases

## P0 — Contract freeze (~2–3 h)

Entry: build plan approved.
Work: write and commit every contract below (C1–C9) plus `demo-fixtures.json` (C8).
Exit: fixtures file in repo root; this document versioned `v1.0`; no code yet.

## P1 — Skeletons (~6–8 h)

Entry: P0 frozen.
Work: FastAPI server with every C2 endpoint stubbed to return spec-conformant canned responses seeded from C8. iOS app shell: `TicketEntity`, `ResaleState` (C1), `ListTicketForResaleIntent`, `CheckResaleStatusIntent`, `AppShortcutsProvider`. All three pass variants (C7) generated and signed from C8; owned variant installs on device.
Exit: `curl` against every endpoint validates against C2; app compiles and the intent appears in Shortcuts; pass in Wallet shows fixture data.

## P2 — Commerce core (~8–10 h)

Entry: P1 exit. Auth: mock token per C5.
Work: `UCPClient` module (typed models mirroring C2), listing creation from a hardcoded `SellPlan`, order polling loop, order-tracking screen bound to C1, server admin routes `simulate-buyer` and `simulate-settlement` moving real state.
Exit: create listing → fire `simulate-buyer` from laptop → app shows `buyerCommitted` within one poll interval. Transfer endpoint callable but ungated (Face ID arrives in P5).

## P3 — Planner (~4–6 h, parallel)

Entry: P1 exit (`/comps` stub live). Independent of P2.
Work: Foundation Models session with `ComparablePricesTool` + `PlatformEligibilityTool`, `@Generable SellPlan` (C4), streaming plan card, availability gate + canned fallback behind debug flag.
Exit: fixture `TicketEntity` in → conformant `SellPlan` out, rendered. Handoff to P2 is the C4 struct — replace P2's hardcoded plan with this output; no other integration surface.

## P4 — Identity (~3–4 h, parallel)

Entry: P1 exit (OAuth stubs live). Independent of P2/P3.
Work: `ASWebAuthenticationSession` + PKCE against `/oauth/authorize` + `/oauth/token`; token to Keychain per C5; branded auto-approving consent page on server.
Exit: real token in Keychain; `UCPClient` picks it up via the C5 fallback rule with zero code changes in P2.

## P5 — Transfer path (~4–5 h)

Entry: P2 exit.
Work: APNs sender on `simulate-buyer` (payload per C6), deep-link routing per C6, Face ID gate (`LAContext`), `POST /orders/{id}/transfer` commit, `simctl push` fallback payload checked into repo.
Exit: full chain live: laptop trigger → push → tap → Face ID → order `transferred` in app and on server.

## P6 — Closure (~2–3 h)

Entry: P5 exit.
Work: `PKPassLibrary.replacePass` swaps to transferred variant on the C1 transition; `MFMessageComposeViewController` prefilled from C8 `friend`; optional `SendUpdateIntent` wrapper.
Exit: pass visibly voids in Wallet; compose sheet appears with correct recipient and copy.

## P7 — Demo assembly (~4–6 h)

Entry: all phases exited.
Work: step 0–2 mock package, seam narration per C9, spec-gap slides (session re-entry, disbursement), two full rehearsals, golden-run screen recording.
Exit: recording exists; demo runs end-to-end twice without touching Xcode.

---

# Contracts

## C1 — State machine & transition ownership

```swift
enum ResaleState: String, Codable {
  case owned, planning, listed, buyerCommitted, transferPending, transferred, settled
}
```

| From | To | Trigger | Owner |
|---|---|---|---|
| owned | planning | intent invoked (pill / shortcut) | app (local) |
| planning | listed | `POST /listings` → 201 | server |
| listed | buyerCommitted | `POST /admin/simulate-buyer` | server |
| buyerCommitted | transferPending | Face ID success, transfer request in flight | app (local) |
| transferPending | transferred | `POST /orders/{id}/transfer` → 200 | server |
| transferred | settled | `POST /admin/simulate-settlement` (mock — spec gap #2) | server |

Server is source of truth for every server-owned state; app-local states never persist server-side. App reconciles on every poll: server state wins.

## C2 — API surface

Base: `http://{LAN_IP}:8000`. All non-admin routes require `Authorization: Bearer` (C5). All bodies JSON.

> **Clarification (v1.0.1):** `/oauth/authorize` and `/oauth/token` are Bearer-exempt — they *establish* the token (browser consent + PKCE), so they cannot require a pre-existing one. Every other non-admin route (`/link`, `/comps`, `/listings`, `/orders/*`) requires Bearer; `/admin/*` are open.

| Method | Path | Purpose | Phase consumed |
|---|---|---|---|
| GET | `/oauth/authorize` | consent page (web) | P4 |
| POST | `/oauth/token` | code+PKCE → token | P4 |
| POST | `/link` | bind identity to commerce account | P4 |
| GET | `/comps?event={name}` | 5–8 sale comps | P3 |
| POST | `/listings` | create resale listing | P2 |
| GET | `/orders/{id}` | order object (poll target) | P2, P5 |
| POST | `/orders/{id}/transfer` | commit ownership transfer | P5 |
| POST | `/admin/simulate-buyer` | listed → buyerCommitted + APNs | P2, P5, P7 |
| POST | `/admin/simulate-settlement` | transferred → settled (mock) | P7 |

Order object (canonical — poll target and push referent):

```json
{
  "orderId": "ord_demo_001",
  "listingId": "lst_demo_001",
  "ticketId": "tkt_demo_001",
  "state": "buyerCommitted",
  "platform": "stubhub",
  "price": 145.00,
  "updatedAt": "2026-07-26T16:40:00-07:00"
}
```

Listings request: `{ "ticketId", "platform", "price", "listingCopy" }` → 201 with `{ "listingId", "orderId", "state": "listed" }` (order pre-created for demo simplicity).

## C3 — TicketEntity canonical shape

One JSON shape used verbatim by the pass generator, server seed, and app entity. Values live only in C8.

```json
{
  "ticketId": "tkt_demo_001",
  "eventName": "<from fixtures>",
  "eventDate": "<ISO8601>",
  "venue": "<from fixtures>",
  "seat": "<from fixtures>",
  "barcodeRef": "<from fixtures>",
  "transferable": true
}
```

Swift `TicketEntity` mirrors these fields exactly; `id == ticketId`.

## C4 — SellPlan (planner → commerce handoff)

```swift
@Generable
struct SellPlan {
  @Guide(description: "Low end of suggested resale price, USD")
  var priceLow: Double
  @Guide(description: "High end of suggested resale price, USD")
  var priceHigh: Double
  var platforms: [PlatformPick]   // ranked
  var rationale: String
  var listingCopy: String
}

@Generable
struct PlatformPick {
  var name: String                // must match a server platform id: "ticketmaster" | "stubhub" | "vividseats"
  var reason: String
}
```

P2 consumes: `platforms.first.name` + user-confirmed price within `[priceLow, priceHigh]` + `listingCopy` → `POST /listings`. Nothing else crosses this boundary.

## C5 — Auth

Header: `Authorization: Bearer {token}` on all non-admin routes.
Mock token: `demo-mock-token` — server accepts it unconditionally in every phase (never removed; it is the P4-cut fallback).
Keychain: service `com.demo.resale`, account `ucp-token`.
Client rule: read Keychain → if absent, use mock token. P4 landing therefore changes zero lines in `UCPClient`.

## C6 — Push payload & deep link

```json
{
  "aps": { "alert": { "title": "Buyer ready", "body": "Your ticket has a committed buyer — authorize the transfer." }, "sound": "default" },
  "type": "buyer_committed",
  "orderId": "ord_demo_001",
  "deepLink": "resaledemo://order/ord_demo_001/transfer"
}
```

Deep link grammar: `resaledemo://order/{orderId}/transfer`. Router precondition: order state ≥ `buyerCommitted`, else show tracking screen instead. Identical payload checked in as `push-fallback.json` for `simctl push`.

## C7 — Pass variants

| ResaleState | Variant file | Visible delta |
|---|---|---|
| owned, planning | `ticket-owned.pkpass` | normal ticket, live barcode |
| listed, buyerCommitted, transferPending | `ticket-listed.pkpass` | header field `Status: Listed for resale` |
| transferred, settled | `ticket-transferred.pkpass` | barcode removed, header `Status: Transferred`, strip dimmed |

All variants share `serialNumber == ticketId` so `replacePass` targets correctly. Swap points: `listed` and `transferred` transitions only.

## C8 — Demo fixtures (single source of truth)

`demo-fixtures.json` at repo root; consumed by the pass generator script, server seed on boot, and the app's debug entity provider. Shape:

```json
{
  "ticket": { /* C3 object with real values */ },
  "comps": [ { "price": 138.0, "soldAt": "…" } ],
  "friend": { "name": "…", "phone": "+1…" },
  "platforms": ["ticketmaster", "stubhub", "vividseats"]
}
```

No component hardcodes demo data outside this file. Changing the event for a different audience = edit one file, regenerate passes, restart server.

## C9 — Seam (mock → real handoff)

The step 2 pill tap is definitionally equivalent to invoking `ListTicketForResaleIntent(ticketId: fixtures.ticket.ticketId)`.
Preconditions at the seam: owned pass installed, server seeded from the same C8, device on demo Wi-Fi, Foundation Models availability check passed (or debug fallback armed).
Narration line at the seam, verbatim in the script: "Everything after this tap is live."

---

# Contract → boundary map

| Contract | Frozen in | Consumed by |
|---|---|---|
| C1 state machine | P0 | P1, P2, P5, P6 |
| C2 API surface | P0 | P1 (stubs), P2, P3, P4, P5 |
| C3 TicketEntity | P0 | P1 (pass + entity + seed) |
| C4 SellPlan | P0 | P3 (producer), P2 (consumer) |
| C5 auth | P0 | P2, P4 |
| C6 push/deep link | P0 | P5 |
| C7 pass variants | P0 | P1 (generate), P6 (swap) |
| C8 fixtures | P0 | P1, P3, P6, P7 |
| C9 seam | P0 | P7 |

Version: v1.0.1 — 2026-07-26 (v1.0.1: C2 OAuth Bearer-exemption clarification)
