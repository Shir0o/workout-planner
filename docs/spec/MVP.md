# MVP Spec: remove mocks, ship a working v1

Last updated: 2026-12-16 (D1: OAuth, #33). Companion to `ARCHIVE.md` (product decisions) and ADRs 0004/0005 (architecture).
**Status (2026-10-21):** Phases 0–3 implemented; deploy pending #40.

This file is the contract the implementation phases build against. If code and this file disagree, fix one of them in the same PR.

## 1. Goal

> Today + logger + editable plans, local and offline → **Connect AI** gives the user an MCP URL → their AI reads plan + history and edits the plan → the edit shows up in the app with Undo → Calendar / Progress come from real logs → export and delete work.

Nothing a user sees may come from `SeedData` except the suggested Galpin plan offered at onboarding.

## 2. Decisions (owner approved 2026-10-21)

| # | Decision | MVP choice | Later (GitHub issue) |
|---|---|---|---|
| D1 | AI connector auth | **Now (#33):** OAuth 2.1 on `https://<host>/mcp` (discovery, dynamic client registration, S256 PKCE); the consent page links the AI app to an existing connection (§4.4.1). `Authorization: Bearer <token>` on `/mcp` is still accepted. **Deprecated:** the token in the URL path, `https://<host>/mcp/<token>`, works as an MCP endpoint while `MCP_LEGACY_TOKEN_URLS` is on (default). The flag only decides that: the app is always given that URL to paste on the consent page. | A short-lived link code, or a real sign-in, on the consent page instead of pasting the connection URL (#34); app shows the connector URL, then the flag goes off |
| D2 | Account | Anonymous device account, created the first time the user taps Connect AI. No email, no sign-in providers. | Apple / Google / passkey / magic link, multi-device restore (#34) |
| D3 | Sync conflicts | Server is the source of truth for the plan. Whole-plan document with an integer `version`. Stale push → 409 + server copy; app replaces its local plan and re-applies nothing (last server write wins). | Field-level merge (#42) |
| D4 | New plan from AI | `create_plan` replaces the active plan immediately, with Undo. | Card + "start after current block" (turn 9k) (#38) |
| D5 | Local storage | SQLite (`sqflite`) on Android/iOS for session history, plans, the active session, plan changes and the sync outbox, copied once from `shared_preferences` and the old copy removed after the verified import. Small settings stay in `shared_preferences`; web keeps `shared_preferences`. | Legacy copy dropped one release after #39 |

Out of MVP (hidden, not deleted, each tracked by an issue): coach (turn 8, #36), paywall / subscriptions / trial / held AI edit (turn 7, #37), push notifications and Live Activity (turn 11, #35), share extension (9j, #43). Also deferred: Cloudflare provisioning + deploy (#40, needs the owner's account), rate limiting (#41).

## 3. Phase 0 — Flutter: strip mocks (no network)

1. **Feature flag.** Add `lib/config/feature_flags.dart` with `const bool kBusinessFeatures = false;`. When false: no Settings entries, cards, or routes for coach, clients, paywall, subscription, trial-ending, held AI edit. Their view files stay in the repo and their widget tests construct them directly.
2. **Seed data.** `SeedData` may only be used for `createGalpinFullBodyPlan()` / `createBlankPlan()` at onboarding and in tests. Remove seed loading of connected AIs, coach clients, held edit, past sessions, other plans from `WorkoutViewModel` (both the storage and no-storage constructors).
3. **History from real logs.** Calendar, day log, Progress (weekly sets, e1RM list, deload countdown), "last: 80×6" hints and the finish summary read `sessionLogs` (`WorkoutSessionLog`). Either derive `PastSession` from `WorkoutSessionLog` or drop `PastSession`; editing a past day must persist via `LocalStorageService`.
4. **Hardcoded values.** Remove: fixed calendar month/date (use today), `18:24` session duration (starts at 0), default selected workout B (pick the next workout after the last logged one, else the first), `alex@hey.com` / `hasAccount = true` (default: no account), hardcoded `mcpServerUrl` / masked token (empty until connected), `_showAiChangeCard = true`.
5. **Generic change + Undo.** Add domain model `PlanChange { id, source ('ai'|'app'), clientName, summary, Plan before, Plan after, int? version, DateTime createdAt, bool undone }`. The AI change card renders from the latest un-undone, un-dismissed `PlanChange` with `source == 'ai'`; Undo restores `before`. Delete the `b-ohp`-specific undo. With no backend there are simply no AI changes, so the card does not appear.
6. **Notifications.** Remove the simulated permission dialog and the "mock preview" sections. Settings → Notifications keeps the switches (stored locally) with a note that delivery comes later. Rest timer keeps in-app haptics only.
7. **Fake account.** Remove `connectMockAccount`. Connect AI with no account shows a "Connect" button that Phase 2 wires to registration.

Done when: `flutter analyze` clean, `dart format` clean, `flutter test` green, and grepping `lib/` for `SeedData.` shows only onboarding/plan-creation uses.

## 4. Phase 1 — Backend (Cloudflare Worker, `backend/`)

### 4.1 Data (new migration `0002_mvp.sql`; may drop/recreate tables, there is no production data)

- `users(id TEXT PK, created_at)`
- `devices(secret_hash TEXT PK, user_id → users ON DELETE CASCADE, created_at, last_seen_at)`
- `api_tokens(id TEXT PK, token_hash TEXT UNIQUE, user_id → users CASCADE, client_name, scopes TEXT JSON array, created_at, last_used_at, revoked_at NULL)`
- `plans(user_id PK → users CASCADE, plan_json TEXT, version INTEGER NOT NULL, updated_at)`
- `sessions(id TEXT, user_id → users CASCADE, workout_key, started_at, ended_at, session_json TEXT, PRIMARY KEY(user_id, id))`
- `plan_changes(id TEXT PK, user_id → users CASCADE, version INTEGER, source 'ai'|'app', client_name, summary, before_json, after_json, rationale, created_at, undone_at NULL)`

All secrets are random 32 bytes, base64url, prefixed (`wpd_` device, `wp_` AI token), stored only as SHA-256 hex. No auth bypass when `DB` is missing: fail closed (500). Drop the unused `CACHE_KV` binding.

### 4.2 Plan JSON

The Worker stores the Flutter `Plan.toJson()` shape (see `lib/domain/models/models.dart`) and must understand it for MCP edits: `workouts[].key/title/exercises[]`, `exercises[].id/name/role('str'|'hyp'|'rot'|'wu')/restTargetSeconds/sets[]/changedByAi/aiChangeDescription/weeksInPlan/meta`, `sets[].id/setNumber/targetWeight/targetReps/unit`. Define matching TypeScript types + zod schemas. The app pushes the plan as a template: set completion fields (`isCompleted`, `actualWeight`, `actualReps`) cleared.

### 4.3 App API (`/v1/*`, `Authorization: Bearer wpd_…`, JSON, CORS allowed)

| Method & path | Body → Response |
|---|---|
| `POST /v1/register` (no auth) | `{}` → `201 {userId, deviceSecret}` |
| `GET /v1/plan` | → `{plan \| null, version}` (version 0 when none) |
| `PUT /v1/plan` | `{plan, baseVersion}` → `200 {version}`; `409 {error, plan, version}` if `baseVersion` ≠ current. Records a `plan_changes` row with `source:'app'`. The server clears set completion fields before storing. |
| `POST /v1/sessions` | `WorkoutSessionLog` JSON → `200 {}`; idempotent upsert on `id` (re-posting an edited past session replaces it) |
| `GET /v1/changes?sinceVersion=N` | → `{version, plan, changes: PlanChange[]}` — changes with `source:'ai'` and `version > N` (N defaults to 0), oldest first, at most the latest 50. Each change: `{id, source, clientName, summary, rationale, before, after, version, createdAt, undoneAt}`; `before`/`after` are plan objects, `before` is `null` only when the change created the user's first plan |
| `POST /v1/changes/:id/undo` | → `200 {version, plan}` (writes `before_json` as a new version, sets `undone_at`, records the undo as an `'app'` change); `409 {error, plan, version}` if a later version exists (so a second undo is also 409); `400` if `before` is `null`; `404` for unknown ids |
| `GET /v1/tokens` | → `[{id, clientName, scopes, createdAt, lastUsedAt, revoked}]` |
| `POST /v1/tokens` | `{clientName, scopes:['read']\|['read','write']}` → `201 {id, token, mcpUrl, connectorUrl}` (token shown once). `connectorUrl` is `<origin>/mcp` (no secret). `mcpUrl` is always `<origin>/mcp/<token>`, the connection URL the user pastes on the OAuth consent page; `MCP_LEGACY_TOKEN_URLS` only decides whether it also works as an MCP endpoint |
| `PATCH /v1/tokens/:id` | `{scopes}` → `200` with the updated token (same shape as the list items); `403` if revoked |
| `DELETE /v1/tokens/:id` · `DELETE /v1/tokens` | revoke one / all → `204`; also removes the OAuth grants linked to them |
| `DELETE /v1/account` | deletes the user and all rows, and the user's OAuth grants → `204` |

Errors: `{error: string}` with 400 (validation), 401 (missing/bad auth), 403 (revoked / scope), 404, 405, 409, 413 (body > 256 KB), 500. Plan/session arrays and strings are bounded (≤14 workouts, ≤30 exercises per workout, ≤20 sets per exercise, ≤300 completed sets per session, names ≤200 chars, free text ≤2000); only the newest 50 `plan_changes` per user are kept, so undoing a pruned change is 404. A device secret is not accepted on `/mcp` and an AI token is not accepted on `/v1` (both 401).

### 4.4 MCP (`/mcp` with OAuth or Bearer; deprecated `/mcp/:token`)

Stateless **Streamable HTTP** transport (upgrade `@modelcontextprotocol/sdk`; use its web-standard transport, one server instance per request, no in-memory session map). Remove the SSE endpoints and the `/u/:userId/*` routes. JSON responses only: `POST` carries JSON-RPC, `GET`/`DELETE` return 405.

Every caller resolves to one AI connection (an `api_tokens` row), whose name and scopes the tools use:
- **OAuth access token** on `/mcp` (§4.4.1). Missing, unknown or expired → 401 with `WWW-Authenticate: Bearer … resource_metadata="<origin>/.well-known/oauth-protected-resource/mcp"`; connection revoked or deleted → 401 `invalid_token`.
- **`Authorization: Bearer wp_…`** on `/mcp`. Unknown token → 401, revoked → 403.
- **Deprecated `/mcp/wp_…`** (secret in the path, so it can end up in the AI app's settings and history, and in any log that records request URLs). Works while `MCP_LEGACY_TOKEN_URLS` is on (default; `false`/`0`/`off` turns it off). Each use logs a deprecation notice naming the connection id, never the token. Off → 410 with the connector URL, without reading the token.

All three go through the same MCP rate limits (#41, `src/ratelimit.ts`): per IP on every `/mcp` request before any credential is looked up (in D1, or in KV for OAuth tokens), then per connection id.

Logging: Workers Logs keeps the Worker's own log lines and errors; they name connections by id, never by token. Invocation logs are off (`observability.logs.invocation_logs: false` in `wrangler.jsonc`) because each one records the full request URL, which for the deprecated URLs holds the token. A live tail (`wrangler tail`, the dashboard's Live view) still shows request URLs while someone is watching; nothing from it is kept.

#### 4.4.1 OAuth 2.1 (`@cloudflare/workers-oauth-provider`, KV binding `OAUTH_KV`)

| Path | Purpose |
|---|---|
| `GET /.well-known/oauth-protected-resource/mcp` | RFC 9728: resource `<origin>/mcp`, authorization server `<origin>` |
| `GET /.well-known/oauth-authorization-server` | RFC 8414 metadata; scopes `read`, `write`; PKCE `S256` only |
| `POST /oauth/register` | RFC 7591 dynamic client registration (clients expire after 90 days unused) |
| `GET/POST /oauth/authorize` | Consent page (ours, `src/authorize.ts`) |
| `POST /oauth/token` | Code exchange (PKCE verified), refresh (rotating), RFC 7009 revocation |

Rate limits (per IP, `CF-Connecting-IP`, checked before the OAuth library reads KV or the consent page reads D1; the existing bindings, under their own keys so they do not share budget with `/v1/register` or `/mcp`): `POST /oauth/register` 5/min (`REGISTER_LIMITER`, `oauth-register:<ip>`); consent form posts 5/min (`REGISTER_LIMITER`, `oauth-consent:<ip>`), the only OAuth request that checks a pasted secret; opening the consent page and `/oauth/token` 300/min (`MCP_IP_LIMITER`, `oauth-ip:<ip>`). Over the limit → 429 with `Retry-After: 60` (an HTML page on `/oauth/authorize`). Discovery documents are static and not limited.

Consent and account linking: the account is anonymous (D2), so there is no web sign-in yet (#34). The page shows the client name (control and bidi characters removed, at most 60 characters, marked unverified for registered clients), the redirect host in its own card above the form (with a warning for localhost) and the access asked for, and asks for the **connection URL** from Connect AI (the `mcpUrl` above, or its bare `wp_` token) in a password field. It is posted to the same origin, never put in a URL, and checked against its SHA-256 like any MCP call; device secrets are refused. Allow links the grant to that connection by id; the grant never holds the secret. On a post, the single-use handle and its `__Host-` cookie are checked and used up before the pasted connection is looked up, so only the browser that opened the page can try one. A wrong, unknown or revoked connection re-shows the page with an error (one message for unknown and revoked) and a fresh handle, and no redirect. Deny redirects with `access_denied`. A request without S256 PKCE is redirected with `invalid_request` (every client, public or confidential). The page cannot be framed (CSP `frame-ancestors 'none'`, `X-Frame-Options: DENY`), is `no-store`, runs no script, and its form needs the single-use handle plus its `__Host-` cookie; cross-site posts get 403.

Scopes: a grant gets what the client asked for (`write` implies `read`), or both when it asked for none. On each request the effective scopes are the token's scopes ∩ the connection's current scopes, so the per-AI Write toggle and Revoke in the app apply at once. Token refresh is refused (`invalid_grant`, grant revoked) once the connection is revoked or deleted. Lifetimes: authorization codes 10 minutes, access tokens 1 hour, a grant (its refresh token) 14 days after the last refresh, dynamically registered clients 90 days after last use.

Refresh tokens rotate on every use, but `@cloudflare/workers-oauth-provider` 1.4.x keeps accepting the previous refresh token until the new one is used, and reuse is not treated as replay (the grant is not revoked). A copied refresh token therefore works while its grant lives. The 14-day idle limit bounds that for a client that is no longer used. **Revoke in Settings → Connect AI is the kill switch:** every MCP request and every refresh re-checks the connection in D1, so access tokens, refresh tokens and token URLs stop at the next request; its grants are also removed from KV (best effort, the D1 check does not depend on it).

Read tools (scope `read`):
- `get_plan {}` → `{version, plan}`
- `get_history {limit?=20 (max 100), exerciseName?}` → sessions newest first, each set with `e1rm` when reps ≤ 5 (Epley `w × (1 + reps/30)`)

Write tools (scope `write`; each bumps `version`, writes a `plan_changes` row with `source:'ai'`, `client_name`, human summary, `rationale`; sets `changedByAi:true` + `aiChangeDescription` on touched exercises):
- `update_exercise {workoutKey, exerciseId, changes:{name?, role?, sets?, reps?, weight?, restTargetSeconds?}, rationale}` (sets/reps/weight regenerate the `sets` array)
- `add_exercise {workoutKey, exercise:{name, role, sets, reps, weight?, restTargetSeconds?}, position?, rationale}`
- `remove_exercise {workoutKey, exerciseId, rationale}`
- `swap_exercise {workoutKey, exerciseId, newName, rationale}` → applies the swap and returns guardrail tips from `guardrails.ts` (non-blocking)
- `create_plan {plan:{name, sourceCitation, totalWeeks, workouts:[{key, title, exercises:[…as add_exercise]}]}, rationale}` → replaces the active plan (D4)

Unknown ids → tool result with `isError:true` and a message listing valid ids. A user with no plan gets a clear error from edit tools ("open the app once to sync your plan, or call create_plan"). Write tools stay listed for read-only tokens and return an `isError` result telling the user to grant write access in the app. Weights use the unit already in the plan (kg if none). `create_plan` sets `currentWeek: 1` and stores the rationale as `whyFullBody`.

### 4.5 Ops
`wrangler.jsonc` keeps placeholder ids (owner provisions; #40), including the `OAUTH_KV` namespace for OAuth (§4.4.1) and the `MCP_LEGACY_TOKEN_URLS` var. Add `npm run typecheck`, tests (vitest + `@cloudflare/vitest-plugin`, the renamed successor of the deprecated `@cloudflare/vitest-pool-workers`, against local D1) covering auth, every `/v1` route, every MCP tool, scope enforcement and 409 paths. Add a `backend` job to `.github/workflows/ci.yml` (install, typecheck, test).

## 5. Phase 2 — Flutter ↔ backend

1. Deps: `http`, `flutter_secure_storage`. Base URL from `--dart-define=API_BASE_URL`, single constant in `lib/config/`. Empty → Connect AI shows "Server not configured".
2. `lib/data/services/api_client.dart` (typed calls for §4.3) and `sync_service.dart`. Device secret in secure storage; `userId`, `planVersion`, outbox in `LocalStorageService`.
3. **Connect AI:** register if needed → `POST /v1/tokens` with chosen name + scopes → show `mcpUrl` with copy button (shown once; afterwards masked). Per-AI write toggle → `PATCH` (read is part of every token, so it shows as always on; revoke removes it); revoke → `DELETE`; list from `GET /v1/tokens` (revoked tokens hidden).
4. **Sync:** only once registered. Local plan edits → `PUT /v1/plan` (409 → adopt server plan, show a small "Plan updated from server" note). Finished sessions → `POST /v1/sessions`. Failed calls go to a persisted outbox, retried on next sync. Pull (`GET /v1/changes`) on app start, on resume, every 60 s while foregrounded, and after each push. New AI changes become `PlanChange`s → AI change card; Undo → `POST /v1/changes/:id/undo`.
5. **Active workout:** a remote plan arriving mid-workout is held and applied when the workout finishes (card says so).
6. **Delete account:** "keep data on phone" → `DELETE /v1/account`, clear device secret/userId/tokens, keep local data. "Erase everything" → same plus wipe local storage. Offline → queue in outbox (ARCHIVE turn 12).
7. Tests use a fake `ApiClient`; no real network in `flutter test`.

## 6. Phase 3 — Integration tests & cleanup
- Worker: end-to-end test: register → push plan → MCP `tools/call update_exercise` via `/mcp/:token` → `GET /v1/changes` shows it → undo restores. OAuth: the SDK client runs discovery → registration → PKCE authorize (consent page) → token → `tools/list` (`backend/test/oauth.test.ts`).
- Flutter: sync service tests (409, outbox retry, mid-workout hold, undo).
- Playwright e2e still green against the web build with no backend configured.
- Update `README.md` (how to run the Worker locally and point the app at it) and `ARCHIVE.md` §10.

## 7. Definition of done (MVP)
With the Worker running (local `wrangler dev` or deployed) and the app built with `API_BASE_URL`: onboard → Connect AI → add `<host>/mcp` in Claude and paste the connection URL on the sign-in page (§4.4.1), or, while the flag is on, paste the URL into Claude → "lower my squat to 4×3" → the change appears in the app with Undo → log a workout → Claude's `get_history` sees it → Calendar/Progress show it → delete account works.

Run it locally: see [README, "Run against a local backend"](../../README.md#run-against-a-local-backend).
