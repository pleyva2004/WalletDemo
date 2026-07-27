# UCP resale demo — project rules

## Source of truth
- `docs/ucp-demo-phases-contracts.md` defines all contracts (C1–C9) and every phase's entry/exit criteria. Contracts are FROZEN at v1.0.
- `docs/ucp-resale-demo-build-plan.md` is background rationale only.
- If implementation reality conflicts with a contract: STOP, describe the conflict, propose a contract diff, and wait for approval. Never silently deviate, never "improve" a contract while coding.

## Hard constraints
- iOS deployment target 26.x. No iOS 27 beta APIs anywhere in the codebase.
- Allowed frameworks: FoundationModels, AppIntents, PassKit, LocalAuthentication, AuthenticationServices, MessageUI, SwiftUI, CryptoKit (SHA-256 for PKCE S256, added P4). Server: Python 3.12+ (3.14 runs the suite green; no version-specific syntax), FastAPI, uvicorn on port 8000.
- Do not restyle, rename, or restructure the existing SwiftUI screens — wire new logic into them with minimal diffs.
- `demo-fixtures.json` at repo root is the only home for demo data (contract C8). Never hardcode event, friend, price, or platform values anywhere else, including tests.

## Working style
- One phase per session unless the prompt says otherwise. Restate and check the phase's entry criteria before writing code; prove exit criteria with runnable evidence before declaring done.
- Contracts become tests before features: C1 → XCTest over the full transition table (legal and illegal edges); C2 → pytest suite hitting the live server; C4 → encode/decode round-trip test.
- Anything only Pablo can do (certificates, device installs, APNs .p8 key, real phone numbers, Face ID enrollment) goes in a final `NEEDS PABLO` list — never fake, stub-and-forget, or mark these done.
- End every session with: exit-criteria table (criterion → evidence), NEEDS PABLO list, and a one-line status for the next session. Then stop.

## Verification commands
- Server: `cd server && uvicorn main:app --port 8000` · tests: `pytest server/tests -q`
- App build: `xcodebuild -scheme <SCHEME> -destination 'platform=iOS Simulator,name=<SIM_NAME>' build`
- App tests: same command with `test`
- If new Swift files fail to compile because they are not in the target and the project does not use buildable folders: stop and print the file list for manual target membership.