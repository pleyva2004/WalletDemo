# UCP resale demo — build plan

Scope: steps 0–2 mocked, steps 3–7 real. Audience: Corey, Mock stage of Concept → Outline → Flow → Mock.

---

## 0. Target configuration (decide first)

**Run the demo on iOS 26.x stable, not the iOS 27 beta.** Every real component in steps 3–7 ships today: Foundation Models framework (iOS 26), App Intents + IndexedEntity (iOS 18+), ASWebAuthenticationSession, LocalAuthentication, PassKit. The only iOS 27 dependency is Siri AI entity/intent schema conformance, and steps 0–2 — the Siri invocation moments — are mocked anyway. Betas fail during live demos; stable does not.

**Demo hardware:** one Face ID iPhone on iOS 26.x with Apple Intelligence enabled (required for Foundation Models availability). Simulator as fallback — Face ID via Features menu, push via `simctl push`, but Wallet behaves better on device.

**Forward-path slide, not forward-path code:** one slide showing the iOS 27 schema-conformance diff (`TicketEntity` adopting the entity schema macro) so Corey sees the Siri AI integration is a ~20-line delta, not a rebuild.

---

## 1. System inventory

Four deliverables:

1. **`ucp-merchant-mock`** — FastAPI server playing the UCP-connected marketplace. The critical path; three other workstreams block on its API.
2. **`ResaleDemo.app`** — SwiftUI iOS app hosting the real flow: App Intents surface, Foundation Models planner, OAuth linking, UCP client, transfer + Face ID, Wallet updates, Messages handoff.
3. **Pass assets** — a signed `.pkpass` event ticket plus its updated/voided variants.
4. **Mock package** — steps 0–2 visuals (Messages content, Siri pill composite) plus the two spec-gap slides.

---

## 2. Cross-cutting: the App Intents surface

This is the demo's Siri contribution — the registry the orchestrator would call. Build it first in the app; every step hangs off these types.

- `TicketEntity: AppEntity, IndexedEntity` — properties: event name, date, venue, seat, barcode ref, `transferable: Bool`, `resaleState` enum. Donate to Spotlight on launch via the App Intents metadata path (no manual CoreSpotlight code needed for basic indexing).
- `ListTicketForResaleIntent: AppIntent` — parameter: `TicketEntity`. Kicks off the 3a planner. This is the intent the pill "invokes."
- `CheckResaleStatusIntent: AppIntent` — returns the order-state snapshot; used in step 5/6 narration.
- `AppShortcutsProvider` — phrases like "Sell my ticket in \(.applicationName)". This is the shipping invocation path standing in for Siri AI until 27.
- `resaleState` machine (single source of truth for the UI and Wallet): `owned → planning → listed → buyerCommitted → transferPending → transferred → settled*` (*settled is the disbursement gap — see §8).

---

## 3. Step-by-step build

### Step 3a — On-device sell planner (Foundation Models)

The moment the asterisk footnote becomes a real model output.

- `import FoundationModels`; gate on `SystemLanguageModel.default.availability` with a graceful fallback card if unavailable.
- `@Generable struct SellPlan` — `suggestedPriceRange: ClosedRange<Decimal>` (or two Decimals), `platforms: [PlatformPick]`, `rationale: String`, `listingCopy: String`.
- Two `Tool` implementations the session can call:
  - `ComparablePricesTool` — hits `GET /comps?event=` on the mock server, returns 5–8 recent sale comps.
  - `PlatformEligibilityTool` — returns which linked marketplaces accept this ticket type.
- `LanguageModelSession(tools:[...], instructions:)` — instructions frame it as a resale advisor; prompt is the serialized `TicketEntity`.
- UI: streaming response into the plan card, then a confirm affordance.
- Time: ~4–6 h including prompt iteration.

### Step 3b — Authorization / account linking (split from 3a in the diagram)

- `ASWebAuthenticationSession` against the mock server's OAuth: authorization-code + PKCE, redirect to a custom scheme (`resaledemo://oauth`).
- Store tokens in Keychain (`kSecClassGenericPassword`); no credential-provider extension — label this precisely in the deck so the password-manager glyph doesn't overclaim.
- Mock server side: `/oauth/authorize` (auto-approving consent page with marketplace branding), `/oauth/token`.
- Time: ~3–4 h both sides.

### Step 4 — UCP client + merchant (the novelty; spend your time here)

Mock server endpoints (name them per the current UCP spec revision and cite the version in the deck — pin it, the spec is young):

- `POST /link` — bind OAuth identity to a commerce account.
- `POST /listings` — create the resale listing from `SellPlan` + `TicketEntity`; returns listing ID.
- `GET /orders/{id}` — order object with state transitions.
- `POST /orders/{id}/transfer` — the ownership-transfer commit (step 5 calls this).
- Admin route `POST /admin/simulate-buyer` — flips the order to buyer-committed and fires the push; this is your live-demo trigger from a laptop.

App side:

- `UCPClient` module: typed request/response models mirroring the spec objects, async/await, token injection from Keychain.
- Order-tracking screen bound to the `resaleState` machine; poll `GET /orders/{id}` every few seconds during the demo (skip webhooks-to-device complexity — APNs carries the one event that matters).
- Time: ~8–12 h. Largest single item; start it day one.

### Step 5 — Buyer-ready event → Face ID → transfer (real, with two flagged gaps)

- Server fires APNs on `simulate-buyer` (token-based auth key, sandbox). Device fallback: `xcrun simctl push` with a canned payload if on simulator.
- Notification deep-links (`resaledemo://order/{id}/transfer`) into the transfer authorization screen.
- `LAContext.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason:)` gates the commit; on success call `POST /orders/{id}/transfer`.
- Gap #1 (name it, don't hide it): no assistant-session re-entry primitive — the event resumes via notification, not via Siri. Gap #2: no disbursement primitive — see §8.
- Time: ~4–5 h including APNs setup.

### Step 6 — Wallet state update

- Recommended: local update via `PKPassLibrary.replacePass(with:)` — swap in the "Transferred" variant (voided barcode, updated back-fields). Demo-sufficient, zero server infra.
- Full-fidelity alternative (only if time remains): the PassKit web service (device registration endpoints + pass-type push) so the pass updates itself; ~6–8 h, cut first.
- Time (recommended path): ~2 h given §5 pass assets exist.

### Step 7 — Close the loop in Messages

- `MFMessageComposeViewController` pre-filled with recipient + "Sold — transferring now 🎟️" style copy; user taps send. One screen, real Messages.
- Optional polish: wrap it as a `SendUpdateIntent` so the deck can say the closing action is itself an App Intent.
- Time: ~1 h.

---

## 4. Mock package (steps 0–2)

- **Step 0** — real Messages thread between two accounts/devices; the content is real even if the intelligence isn't. Cheaper and more credible than a SwiftUI replica.
- **Step 1** — make the Wallet half real: a signed `.pkpass` event ticket costs ~2 h and upgrades fidelity for free. Mock only the *identification* (the entity-extraction claim), not the pass.
- **Step 2** — the Siri suggestion pill: SwiftUI overlay rendered above the Messages screenshot, or a screen-recording composite in Keynote. Tapping it (or the scripted cut) fires `ListTicketForResaleIntent` — the seam where mock hands to real.
- Scripted narration card marking the seam explicitly: "everything after this tap is live."

---

## 5. Infrastructure & provisioning

- Pass Type ID + signing certificate from the developer account; sign with the `signpass` sample or `openssl smime`. Three pass variants: owned, listed, transferred/void.
- APNs auth key (`.p8`) for token-based push from FastAPI (`pyapns2` or raw JWT + HTTP/2).
- Server reachable from device: same Wi-Fi + local IP, or a tunnel; hardcode the base URL behind a build flag.
- Xcode project: iOS 26 deployment target, App Intents in the app target (not an extension) for fastest iteration.

---

## 6. Build sequence

1. Mock merchant server skeleton + all endpoint stubs (unblocks everything). 
2. `TicketEntity` / intents / state machine in the app.
3. Pass creation + add-to-Wallet.
4. Step 4 UCP client + order tracking against live stubs.
5. Step 3a planner (needs `/comps` up).
6. Step 3b OAuth.
7. Step 5 push + Face ID + transfer.
8. Step 6 pass swap; step 7 Messages.
9. Mock package + deck integration.
10. Two full rehearsals with `simulate-buyer` fired from the laptop; record a backup screen capture of the golden run.

Rough total: ~30–40 focused hours. Backup recording is non-negotiable — live demos get one failure for free only if the recording exists.

---

## 7. Risks & cut lines

- Foundation Models unavailable on demo device (Apple Intelligence off, model not downloaded) → preflight check in-app + canned `SellPlan` fallback behind a debug flag.
- APNs flakiness on venue Wi-Fi → `simctl push` fallback and the local-notification stub.
- Cuts, in order, if time compresses: PassKit web service (already cut), 3b OAuth (inject a mock token, keep the consent screen as a static shot), Spotlight donation, step 7 intent wrapper (keep the compose sheet).
- Do not cut: step 4 client/server, Face ID gate, pass swap — they are the thesis.

---

## 8. Spec-gap slides (deliverable, not a footnote)

Two named UCP extensions the demo surfaces, framed the same way as the earlier credential-provider-to-asset-custody flag:

1. **Assistant session re-entry** — merchant-initiated events (buyer ready) have no primitive to resume an assistant conversation; today's path is push → app. Proposed shape: an event object the orchestrator can subscribe to per order.
2. **Disbursement** — UCP has no payout primitive; `settled` state is shown as an out-of-band mock, explicitly labeled on screen. Proposed shape: a disbursement object mirroring the order object, terminating at Wallet (consistent with UCP arrows ending at Wallet, not Siri).

These two slides are what make the demo a spec contribution rather than an integration exercise.
