# 0005: Model Context Protocol (MCP) Streamable HTTP/SSE Relay on Cloudflare Workers

> **Status: partly superseded** by `docs/spec/MVP.md` §4 (2026-10-21): stateless Streamable HTTP at `/mcp/<token>` (or `/mcp` + Bearer) replaces SSE and the `/u/:userId/*` routes, the app syncs through `/v1/*`, and the tool set is `get_plan`, `get_history`, `update_exercise`, `add_exercise`, `remove_exercise`, `swap_exercise`, `create_plan`.

## Context
External AI assistants (Claude Desktop, Gemini, ChatGPT) can interact with a user's workout schedule and history via the Model Context Protocol (MCP). Because the mobile Flutter client runs offline-first inside mobile sandbox environments with transient IP addresses and cellular firewalls, external agents cannot initiate inbound connections directly to the mobile device.

To support remote AI agents while preserving user security, data ownership, and Dr. Andy Galpin's training guardrails, we require a lightweight, zero-maintenance cloud relay.

## Decisions

1. **Hosting Platform**: Cloudflare Workers using TypeScript and `@modelcontextprotocol/sdk`. Deployed at `mcp.workoutplanner.app/u/:userId` using Cloudflare's serverless edge infrastructure ($0/mo cost profile).
2. **Transport Standard**: Server-Sent Events (SSE) with HTTP POST message forwarding adhering to the official MCP specification:
   - `GET /u/:userId/sse`: SSE streaming channel returning session endpoints and streaming JSON-RPC responses.
   - `POST /u/:userId/message?sessionId=:sessionId`: Incoming JSON-RPC 2.0 tool invocation endpoint.
3. **Authentication & Granular Scopes (Screen 5c)**:
   - Bearer token authentication per connected AI client (`wp_...`).
   - Granular capability-based scopes: `read` vs `write`.
   - Read-only clients (e.g. ChatGPT advice-only) can inspect workouts and history but cannot mutate plans.
   - Read-write clients (e.g. Claude) can adjust workouts with recorded rationales.
   - Users can revoke access per client instantly from the mobile app (Screen 5c).
4. **State & Persistence**:
   - Cloudflare D1 (SQLite) stores active plans, workout session histories, client tokens, and an immutable `ai_change_log`.
   - Mobile app pushes local updates via `POST /u/:userId/sync/push` and pulls remote AI adjustments via `GET /u/:userId/sync/pull`.
5. **Tool Schemas & Contracts**:
   - `get_today_workout`: Retrieves current workout, week of block, and target exercises.
   - `get_workout_history`: Retrieves logged sessions with sets, reps, load, and e1RM PRs (Epley formula: $w \cdot (1 + \text{reps} / 30)$).
   - `update_plan`: Updates plan exercises with required AI citation and sets `changedByAi: true`.
   - `suggest_swap`: Evaluates exercise swap guardrails (e.g., preserving conjugate micro-variations for lifts younger than 3 weeks).

## Consequences
- Enables instant multimodal AI interaction from any MCP-compliant platform without requiring mobile devices to maintain open socket tunnels.
- Preserves full user control: AI modifications are clearly attributed and reversible in the mobile UI.
- Maintains zero recurring infrastructure costs on Cloudflare's free tier.
