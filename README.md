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
Release builds read the deployed Worker URL from the `API_BASE_URL` repository variable. On the Android emulator use `http://10.0.2.2:8787` (debug builds allow plain http). Connect AI then hands out an MCP URL of the form `<API_BASE_URL>/mcp/<token>` (e.g. `http://localhost:8787/mcp/wp_…`) you can paste into an MCP client. Claude Code: `claude mcp add --transport http workout-planner <url>`. Claude Desktop: add it as a custom connector (remote servers may need a public URL, e.g. `npx wrangler dev --remote` or a tunnel). On iOS, plain http to local addresses is allowed via `NSAllowsLocalNetworking`.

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
