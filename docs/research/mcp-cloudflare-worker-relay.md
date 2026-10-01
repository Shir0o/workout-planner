# Research: Model Context Protocol (MCP) Streamable HTTP/SSE Relay on Cloudflare Workers

**Date**: 2026-10-01  
**Author**: Wayfinder Research Agent  
**Context**: Wayfinder Ticket #5, ADR 0002, ADR 0004, Screen 5c (Settings → Connect AI)  
**Target Endpoint**: `https://mcp.workoutplanner.app/u/:userId`

---

## 1. Executive Summary

Workout Planner is an offline-first Flutter application allowing lifters to execute hypertrophy and strength training based on Dr. Andy Galpin's evidence-based principles. To unlock multimodal reasoning and personalized plan adjustments without running heavy proprietary LLM infrastructure or recurring cloud hosting bills, the application implements the **Model Context Protocol (MCP)**.

By deploying an MCP Relay on **Cloudflare Workers** utilizing `@modelcontextprotocol/sdk`, users can connect external AI interfaces—including **Claude Desktop / Claude Coworker**, **ChatGPT**, and **Gemini**—directly to their live workout database via secure, scoped bearer tokens ($0/month on Cloudflare's free tier).

This document details the architectural specification, transport mechanics (SSE vs Streamable HTTP), authentication/authorization model (Screen 5c read vs write scopes), storage design (Cloudflare D1 + KV), tool contracts matching Flutter's domain models, and Galpin guardrails.

---

## 2. Background & Requirements

### 2.1 The Problem
- **Mobile Environment Limits**: Mobile devices running Flutter operate behind dynamic NATs, cellular firewalls, and aggressive OS background suspend routines (iOS background freeze, Android Doze). Direct inbound TCP connections to an in-app server are impossible while away from local WiFi.
- **External Client Compatibility**: Frontier AI clients (Claude Desktop, custom GPTs, Gemini Extensions) connect to MCP tools over web transports—principally Server-Sent Events (SSE) with HTTP POST message endpoints or Streamable HTTP.
- **Privacy & Security**: Users want external AI models to read session logs and suggest adjustments, but must retain full granular control. A user may grant Claude read/write access to mutate plans, while granting ChatGPT read-only analysis access, with single-tap revocation (Screen 5c).

### 2.2 Core Requirements
1. **Edge Deployment**: Cloudflare Workers edge runtime (V8 isolates, global low-latency routing, zero cold starts, generous free tier).
2. **Unified Route**: `mcp.workoutplanner.app/u/:userId` providing standard MCP SSE handshake (`GET`) and message dispatch (`POST`), with multi-tenant isolation keyed by `:userId`.
3. **Scoped Bearer Authentication**:
   - Bearer token verification: `Authorization: Bearer wp_<random_token>`.
   - Per-token metadata: Client identifier (`claude`, `chatgpt`, `gemini`), human label, permissions (`["read"]` vs `["read", "write"]`), active/revoked status, and last active timestamp.
   - Read-only clients calling mutating tools (`update_plan`) receive structured MCP errors or rejection payloads.
4. **Offline-First Synchronization**:
   - Mobile app pushes latest local state (workout plans, logs, PR records) via authenticated sync endpoints (`POST /u/:userId/sync/push`).
   - Mobile app pulls remote AI mutations (`GET /u/:userId/sync/pull`).
   - Mutations made by AI clients flag affected exercises (`changedByAi: true`, `aiChangeDescription: "..."`) so the Flutter UI renders the lime badge and undo card (Screen 5a).
5. **Galpin Guardrails**:
   - Guardrail validation enforced in tool logic (e.g., swapping lifts before 3 weeks triggers micro-variation recommendations rather than arbitrary replacements).

---

## 3. Protocol Architecture & Cloudflare Worker Implementation

### 3.1 Model Context Protocol (MCP) Transport Mechanics
The official `@modelcontextprotocol/sdk` supports multiple transport abstractions:
1. `StdioServerTransport`: Local process stdin/stdout (standard for desktop-local tools).
2. `SSEServerTransport`: Two-endpoint HTTP transport:
   - `GET /u/:userId/sse`: Client opens long-lived SSE stream. The server generates a unique `sessionId` and sends an initial `endpoint` event pointing to `/u/:userId/message?sessionId=<sessionId>`.
   - `POST /u/:userId/message?sessionId=<sessionId>`: Client sends JSON-RPC 2.0 requests. Server processes the request and streams JSON-RPC responses over the open SSE connection.

### 3.2 Cloudflare Workers Web Standard Compatibility
Cloudflare Workers implement the Web standard `TransformStream`, `ReadableStream`, and `Response`. In a standard Node.js server, `SSEServerTransport` accepts Node `IncomingMessage` and `ServerResponse` streams.

In Cloudflare Workers, we bridge Web standard Streams using either:
1. A Workers-native adapter wrapping `ReadableStreamDefaultController` to emit formatted SSE events (`event: message\ndata: ...\n\n`) and keep-alive pings (`: ping\n\n`).
2. Integrating `@modelcontextprotocol/sdk/server/sse.js` via lightweight Web-to-Node stream polyfill or native Web standards handler.

#### SSE Stream Lifecycle on Cloudflare Workers
```mermaid
sequenceDiagram
    autonumber
    actor AI as External AI (Claude/Gemini/ChatGPT)
    participant CF as Cloudflare Worker (/u/:userId)
    participant D1 as Cloudflare D1 (SQLite)
    participant App as Flutter Mobile App

    App->>CF: POST /u/:userId/sync/push (Latest Plan + Logs)
    CF->>D1: Store Plan & History JSON
    
    AI->>CF: GET /u/:userId/sse (Bearer wp_claude_xxx)
    CF->>D1: Validate Token & Scopes
    CF-->>AI: 200 OK (text/event-stream)<br/>event: endpoint\ndata: /u/:userId/message?sessionId=abc-123
    
    AI->>CF: POST /u/:userId/message?sessionId=abc-123<br/>{"jsonrpc":"2.0","method":"tools/call","params":{"name":"get_today_workout"}}
    CF->>D1: Query Active Plan for :userId
    CF-->>AI: (Via SSE Stream) JSON-RPC Response: Workout A (Back Squat, Bench...)
    
    AI->>CF: POST /u/:userId/message?sessionId=abc-123<br/>{"jsonrpc":"2.0","method":"tools/call","params":{"name":"suggest_swap","arguments":{"currentExercise":"Overhead press","proposedExercise":"Close-grip press","week":2}}}
    CF-->>AI: (Via SSE Stream) Evaluation: Approved micro-variation (<3 weeks conjugate rule)
```

---

## 4. Storage & State Management Architecture

Cloudflare provides two storage primitives that fit this architecture: **Cloudflare D1** (Serverless SQL based on SQLite) and **Cloudflare KV** (Low-latency Key-Value store).

### 4.1 Storage Selection: Cloudflare D1
**Cloudflare D1** is selected as the primary relational and state storage engine:
1. **Schema Integrity**: Relational constraints between users, bearer tokens, active plans, workouts, and audit change logs.
2. **Audit & Revertibility**: Every mutation made by an external AI client creates an immutable audit row in `ai_change_log`, enabling the mobile app to display AI change histories and execute rollbacks.
3. **Cost Efficiency**: D1 provides 5 million read rows/day and 100,000 write rows/day on the free tier—abundantly exceeding typical personal workout logging volumes.
4. **Cloudflare KV (Cache Layer)**: Can optionally cache active read tokens for sub-10ms edge token authorization.

### 4.2 Database Schema (D1 SQL)

```sql
-- Users table
CREATE TABLE IF NOT EXISTS users (
    id TEXT PRIMARY KEY,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Client API tokens (Screen 5c)
CREATE TABLE IF NOT EXISTS api_tokens (
    token_hash TEXT PRIMARY KEY,
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    client_name TEXT NOT NULL, -- 'Claude', 'ChatGPT', 'Gemini', 'Custom'
    scopes TEXT NOT NULL,      -- JSON array: '["read"]' or '["read", "write"]'
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    last_used_at TIMESTAMP,
    is_revoked INTEGER DEFAULT 0
);
CREATE INDEX IF NOT EXISTS idx_api_tokens_user ON api_tokens(user_id);

-- Current Workout Plans
CREATE TABLE IF NOT EXISTS user_plans (
    user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    plan_json TEXT NOT NULL,
    current_week INTEGER NOT NULL DEFAULT 1,
    total_weeks INTEGER NOT NULL DEFAULT 12,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Session Workout History & Logs
CREATE TABLE IF NOT EXISTS workout_sessions (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    workout_key TEXT NOT NULL, -- 'A', 'B', 'C'
    completed_at TIMESTAMP NOT NULL,
    duration_minutes INTEGER,
    volume_kg REAL NOT NULL,
    completed_sets INTEGER NOT NULL,
    total_sets INTEGER NOT NULL,
    session_json TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_sessions_user_date ON workout_sessions(user_id, completed_at DESC);

-- AI Change Log (for Lime card undo & provenance)
CREATE TABLE IF NOT EXISTS ai_change_log (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    token_client TEXT NOT NULL,
    exercise_id TEXT NOT NULL,
    before_json TEXT NOT NULL,
    after_json TEXT NOT NULL,
    citation_or_rationale TEXT,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    is_undone INTEGER DEFAULT 0
);
```

---

## 5. Authentication & Scoped Authorization (Screen 5c)

In Screen 5c of the design spec, each external AI client possesses an independent bearer token with configurable privileges:
- **Client Identity**: `Claude`, `ChatGPT`, `Gemini`, or generic MCP agent.
- **Scopes**:
  - `read`: Access to `get_today_workout`, `get_workout_history`, `suggest_swap`.
  - `write`: Access to `update_plan`.
- **Revocation**: Mobile user toggles "Revoke" in Screen 5c, setting `is_revoked = 1` in D1 and invalidating active SSE connections for that client.

### Token Verification Flow
```typescript
interface TokenAuthContext {
  userId: string;
  clientName: string;
  scopes: ('read' | 'write')[];
}

async function verifyBearerToken(req: Request, env: Env, expectedUserId: string): Promise<TokenAuthContext> {
  const authHeader = req.headers.get('Authorization');
  if (!authHeader?.startsWith('Bearer ')) {
    throw new McpAuthError('Missing or malformed Authorization header');
  }
  const token = authHeader.substring(7).trim();
  const tokenHash = await sha256(token);

  const row = await env.DB.prepare(
    `SELECT user_id, client_name, scopes, is_revoked 
     FROM api_tokens 
     WHERE token_hash = ? AND user_id = ?`
  ).bind(tokenHash, expectedUserId).first<{
    user_id: string;
    client_name: string;
    scopes: string;
    is_revoked: number;
  }>();

  if (!row || row.is_revoked === 1) {
    throw new McpAuthError('Unauthorized: Token invalid or revoked');
  }

  // Update last_used_at asynchronously
  env.DB.prepare(
    `UPDATE api_tokens SET last_used_at = CURRENT_TIMESTAMP WHERE token_hash = ?`
  ).bind(tokenHash).run();

  return {
    userId: row.user_id,
    clientName: row.client_name,
    scopes: JSON.parse(row.scopes),
  };
}
```

---

## 6. MCP Tool Contracts Matching Flutter Domain Models

The MCP Relay exposes 4 core tools. All schemas strictly reflect the Flutter app's domain models (`Plan`, `Workout`, `Exercise`, `WorkoutSet`, `ExerciseRole`).

### 6.1 `get_today_workout`
Returns today's target workout, the current week of the training block, and scheduled exercises with set/rep/weight prescriptions.
- **Scope required**: `read`
- **Input Schema**:
  ```json
  {
    "type": "object",
    "properties": {
      "preferredWorkoutKey": {
        "type": "string",
        "enum": ["A", "B", "C"],
        "description": "Optional specific workout to view. Defaults to next scheduled workout."
      }
    }
  }
  ```
- **Output**: JSON payload matching `Workout` domain model, plus plan metadata (week, total weeks, citation).

### 6.2 `get_workout_history`
Returns past logged workouts, completed sets, volumes, and estimated 1RM PR calculations (calculated via Epley formula: $w \cdot (1 + \text{reps} / 30)$ for sets $\le 5$ reps).
- **Scope required**: `read`
- **Input Schema**:
  ```json
  {
    "type": "object",
    "properties": {
      "limit": {
        "type": "integer",
        "minimum": 1,
        "maximum": 30,
        "default": 10,
        "description": "Number of historical sessions to retrieve."
      },
      "exerciseId": {
        "type": "string",
        "description": "Optional exercise ID filter to retrieve specific historical lift performance."
      }
    }
  }
  ```

### 6.3 `update_plan`
Allows external AI clients with `write` scope to update the user's active workout plan. Any modified exercise is automatically stamped with `changedByAi: true` and an explanation citation.
- **Scope required**: `write`
- **Input Schema**:
  ```json
  {
    "type": "object",
    "required": ["workoutKey", "exerciseId", "updates", "citationOrRationale"],
    "properties": {
      "workoutKey": {
        "type": "string",
        "enum": ["A", "B", "C"],
        "description": "Target workout key"
      },
      "exerciseId": {
        "type": "string",
        "description": "Target exercise ID to mutate"
      },
      "updates": {
        "type": "object",
        "properties": {
          "name": { "type": "string" },
          "meta": { "type": "string" },
          "restTargetSeconds": { "type": "integer" },
          "sets": {
            "type": "array",
            "items": {
              "type": "object",
              "required": ["setNumber", "targetWeight", "targetReps"],
              "properties": {
                "setNumber": { "type": "integer" },
                "targetWeight": { "type": "number" },
                "targetReps": { "type": "integer" }
              }
            }
          }
        }
      },
      "citationOrRationale": {
        "type": "string",
        "description": "Evidence citation or clinical rationale displayed on the lime badge in-app."
      }
    }
  }
  ```

### 6.4 `suggest_swap`
Evaluates exercise swaps against Dr. Andy Galpin's training guardrails without directly mutating the plan:
1. **< 3 Weeks Rule**: Core lifts require 3 weeks of neurological adaptation. Swapping early recommends a **micro-variation** (grip width, tempo, bar variant) instead of a wholesale exercise swap.
2. **Conjugate Micro-Variations**: Example: replacing Overhead Press with Close-Grip Press preserves movement pattern and pressing load while relieving shoulder impingement.
3. **Volume & Frequency Preservation**: Validates that target muscle group weekly sets remain between 10–20 working sets.
- **Scope required**: `read`
- **Input Schema**:
  ```json
  {
    "type": "object",
    "required": ["currentExercise", "proposedExercise", "weekOfBlock"],
    "properties": {
      "currentExercise": { "type": "string" },
      "proposedExercise": { "type": "string" },
      "weekOfBlock": { "type": "integer" },
      "reason": { "type": "string", "description": "User discomfort, equipment limitation, or goal shift." }
    }
  }
  ```
- **Output**:
  ```json
  {
    "allowed": true,
    "isMicroVariation": true,
    "guardrailTriggered": "LIFT_LEARNING_PERIOD",
    "recommendation": "Week 2 is within the initial 3-week adaptation window. Close-grip press is recommended as a conjugate micro-variation over overhead press to maintain pressing mechanics while accommodating shoulder comfort.",
    "suggestedMeta": "4×4 · 50 kg",
    "restTargetSeconds": 180
  }
  ```

---

## 7. Synchronization Mechanics with Flutter Mobile App

The mobile app remains the single source of truth when working offline in the gym.
1. **Push Sync**: Upon completing a workout or updating local state, the mobile app calls:
   `POST https://mcp.workoutplanner.app/u/:userId/sync/push`
   Body contains the serialized `Plan` and newly recorded `WorkoutSession`.
2. **Pull Sync**: When opening the app or pulling down to refresh:
   `GET https://mcp.workoutplanner.app/u/:userId/sync/pull`
   Returns any pending AI mutations recorded in `ai_change_log`.
3. **Undo UI**: If an AI adjusted an exercise, the UI shows the Lime change card (Screen 5a). Tapping "Undo" sends a sync request restoring `before_json` and marking `is_undone = 1`.

---

## 8. Conclusion & Implementation Roadmap

Deploying the MCP Relay on Cloudflare Workers provides:
1. Native Web standard Server-Sent Events (SSE) compatible with desktop and cloud AI agents.
2. Zero server maintenance and zero idle compute costs ($0/mo).
3. Fine-grained security with per-agent bearer tokens and revocable read/write scopes.
4. Seamless integration with the Flutter client's domain schema and Dr. Galpin's exercise science principles.
