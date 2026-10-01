# 0004: State Management, Persistence, and Cloudflare Worker MCP Relay

## Context
Following the Wayfinder grilling process, we evaluated the state management layer, storage strategy, MCP sync relay, and test infrastructure for the private repository.

## Decisions

1. **State Management & Architecture**: Flutter MVVM using pure `ChangeNotifier` and `ListenableBuilder` (Provider pattern). Avoids code-generation friction, conforms to Flutter architectural best practices, and matches existing repository patterns in `@Shir0o`.
2. **Local Persistence Engine**: Offline-first storage using structured SQLite (via `sqflite`/`drift` or lightweight atomic JSON store) allowing instant 60fps set updates and resilient offline gym logging.
3. **MCP Sync Relay**: Cloudflare Worker with TypeScript and `@modelcontextprotocol/sdk` deployed under `backend/`. Uses Cloudflare D1/KV for token authentication and state synchronization, costing $0/month while natively supporting persistent SSE streams for external AI clients (Claude Desktop, Gemini, ChatGPT).
4. **Testing Architecture**:
   - Flutter unit and widget tests (`flutter test`) for domain calculations (e1RM via Epley formula, Galpin 3-5 rules, volume balance, rest timer).
   - Playwright E2E suite executed against the Flutter Web release build in GitHub Actions constrained to mobile viewport (iPhone 14 / 390x844).
5. **CI/CD Execution**: Standardized on Linux runners (`ubuntu-latest`) to preserve private GitHub Actions compute quota (1x consumption multiplier vs 10x for macOS).
