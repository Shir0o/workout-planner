# 0006: Pro Entitlements, Store Billing and Held AI Edits

## Context

ADR 0003 defined the tiers and the expiry rules. The v1 build shipped the tier
UI but kept it behind `kBusinessFeatures = false`, and the Worker handed every
registered device a write-scoped MCP token. Nothing charged anyone, and nothing
could: the subscription lived in `shared_preferences`, restore was simulated,
and the server had no idea what tier a user was on.

## Decision

**The server owns the entitlement.** `entitlements` stores facts only: when the
trial started and ends, when paid time ends, and where it came from (`trial`,
`store`, `comp`). `resolveEntitlement` derives `free | trial | pro` and
`canWrite` on every read, so an expired row cannot keep claiming Pro.

**One trial per account.** `POST /v1/entitlement/trial` inserts
`trial_started_at` once. A second call returns 409. Reinstalling the app does
not restart the trial because the account, not the device, owns it.

**Free keeps read access; Pro buys writes.** A Free user can connect an AI and
let it read the plan and history. When that AI calls a write tool, the Worker
stores the call in `held_edits` and returns an error explaining that the change
is saved. The app shows the held edit on Today. Applying it calls
`POST /v1/held-edits/:id/apply`, which re-checks `canWrite` and then replays the
same planner code the MCP tool would have run.

**Receipts are checked on the Worker.** `POST /v1/entitlement/verify` takes the
iOS app receipt or the Android purchase token and asks Apple or Google for an
expiry date. Only a confirmed future expiry grants Pro. When neither
`APPLE_SHARED_SECRET` nor `GOOGLE_SERVICE_ACCOUNT_JSON` is configured, the
endpoint returns 503 and the app reports that the store is not available in the
build. The client never reports its own tier.

**Recovery codes stand in for sign-in.** Store restore needs a stable account,
and real sign-in is still issue #34. `POST /v1/account/recovery` rotates a
32-byte code (stored hashed). `POST /v1/account/recover` attaches a new device
secret to that account. The app exposes this as Settings → Move to a new phone.

## Consequences

- The app reads `GET /v1/entitlement` on every sync. The paywall, the trial
  card and the held-edit card all use that value.
- `BUSINESS_FEATURES` is now a `--dart-define`, so one codebase can produce the
  free build and the paid build without editing source.
- Billing cannot be exercised end to end until the two products exist in App
  Store Connect and Play Console and the Worker has the store secrets.
- `POST /v1/entitlement/verify` and `/v1/account/recover` need rate limiting
  before public launch (issue #41). A 32-byte code is not guessable, but the
  endpoints are unauthenticated by design.
- The coach tier still has no server model. Its local screens remain a
  prototype behind the same flag.
