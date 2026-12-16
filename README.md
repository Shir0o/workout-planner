# Workout Planner

An offline-first personal strength training workout logger built with Flutter, designed for personal use first with zero-AI-inference-cost architecture (users connect their external AI assistant via Model Context Protocol).

## Tech Stack
- **Client**: Flutter (Dart 3.13+) • MVVM Architecture (`Provider` / `ChangeNotifier`)
- **Typography & Theme**: Archivo Condensed + JetBrains Mono, Dark Athletic palette (#0D0E0B, #C8F25A lime, #F2B84B amber)
- **Protocol**: Model Context Protocol (MCP) server & sync relay
- **CI/CD**: GitHub Actions (Linux 1x runners, Flutter analyze/test, Playwright E2E, Release Please, Dependabot)

## Development

### Prerequisites
- Flutter SDK (stable)
- Dart SDK 3.13+
- Node.js 22 or newer for the Worker in `backend/`. The repo pins Node 24 in `.nvmrc`.

### Running the App
```bash
# Get dependencies
flutter pub get

# Run on Chrome (Web)
flutter run -d chrome

# Run on ios simulator or another connected device
flutter run
```

### Testing & Validation
```bash
# Static analysis
flutter analyze

# Verify code formatting
dart format --output=none --set-exit-if-changed .

# Unit and widget tests
flutter test --coverage
```

### Run against a local backend
The app syncs with the Cloudflare Worker in `backend/` when built with `API_BASE_URL`; without it, Connect AI shows "Server not configured" and everything stays on the device.
```bash
cd backend
nvm use
npm ci
npx wrangler d1 migrations apply workout-planner-db --local
npx wrangler dev
# in another terminal, from the repo root
flutter run --dart-define=API_BASE_URL=http://localhost:8787
```
Release builds read the deployed Worker URL from the `API_BASE_URL` repository
variable. Set `PRIVACY_POLICY_URL` the same way once the policy is published. On the Android emulator use `http://10.0.2.2:8787` (debug builds allow plain http). On iOS, plain http to local addresses is allowed via `NSAllowsLocalNetworking`.

### Connect an AI app
Connect AI creates a connection (name plus read or read/write) and shows its connection URL once, `<API_BASE_URL>/mcp/wp_…`. Treat that URL as a password.

- **AI apps with OAuth sign-in (recommended):** MCP clients that support the MCP authorization spec with dynamic client registration, such as Claude custom connectors and Claude Code. Add the connector URL **without** the token, `<API_BASE_URL>/mcp` (e.g. `claude mcp add --transport http workout-planner http://localhost:8787/mcp`). The app opens the Forma sign-in page; paste the connection URL there and choose Allow. The secret goes only to the Worker, never into the AI app or a URL. The sign-in lasts while the AI app uses it at least once every 14 days.
- **Header token:** clients that only take a static header can send `Authorization: Bearer wp_…` to `<API_BASE_URL>/mcp`.
- **Token URL (deprecated):** pasting the full `/mcp/wp_…` URL into the AI app still works while the Worker's `MCP_LEGACY_TOKEN_URLS` var is `true` (the default), but the secret then sits in the AI app's settings and history, and in any log that records request URLs (the Worker's invocation logs are off for this reason). It will be turned off; reconnect with OAuth. Turning it off does not change the connection URL Connect AI shows: that is still what you paste on the sign-in page.

**Revoke in Connect AI is the kill switch.** It ends that AI's access at the next request, whichever way it connected: OAuth access and refresh tokens, header tokens and token URLs. Its Write toggle applies at once too.

OAuth needs `https`, or `http://localhost` for local development; remote AI apps need a public URL (`npx wrangler dev --remote` or a tunnel). Locally, `wrangler dev` simulates the `OAUTH_KV` namespace. Details: `docs/spec/MVP.md` D1 and §4.4.

### Enable Pro and billing
The paid build turns on the paywall with `BUSINESS_FEATURES`; the server gates
MCP writes whether or not the flag is set.
```bash
flutter run --dart-define=API_BASE_URL=http://localhost:8787 \
  --dart-define=BUSINESS_FEATURES=true
```
Create two auto-renewable products in App Store Connect and Play Console with a
7-day introductory trial. Their ids must match `lib/config/pricing.dart`:
`forma_pro_monthly` ($4.99) and `forma_pro_yearly` ($29.99).

The Worker checks receipts server-side. Set the store credentials before
expecting a purchase to become Pro:
```bash
cd backend
npx wrangler secret put APPLE_SHARED_SECRET          # App-specific shared secret
npx wrangler secret put GOOGLE_SERVICE_ACCOUNT_JSON  # Play Developer service account
npx wrangler d1 migrations apply workout-planner-db --remote
```
Without those secrets `POST /v1/entitlement/verify` returns 503 and the paywall
reports that the store is not available in this build. The seven-day server
trial still works, which is enough to exercise the gate locally.

`GET /v1/entitlement` is the source of truth for the paywall. Free accounts can
connect an AI read-only; write calls are stored as held edits and applied after
upgrading. See `docs/adr/0006-entitlements-and-billing.md`.

### Deploy the Worker
```bash
cd backend
nvm use
npm ci
npx wrangler d1 migrations apply workout-planner-db --remote
npx wrangler deploy
gh variable set API_BASE_URL -R Shir0o/workout-planner --body "https://<worker>.<account-subdomain>.workers.dev"
```
`wrangler deploy` prints the `workers.dev` URL. Set `API_BASE_URL` from that URL so release builds can reach the Worker.
