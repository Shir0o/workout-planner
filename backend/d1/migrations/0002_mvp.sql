-- 0002_mvp.sql
-- MVP schema (docs/spec/MVP.md §4.1). Replaces 0001; there is no production data.
-- Timestamps are ISO 8601 UTC strings written by the Worker.

DROP TABLE IF EXISTS ai_change_log;
DROP TABLE IF EXISTS workout_sessions;
DROP TABLE IF EXISTS user_plans;
DROP TABLE IF EXISTS api_tokens;
DROP TABLE IF EXISTS users;

CREATE TABLE users (
    id TEXT PRIMARY KEY,
    created_at TEXT NOT NULL
);

-- Device secrets (wpd_…) used by the app; only the SHA-256 hex is stored.
CREATE TABLE devices (
    secret_hash TEXT PRIMARY KEY,
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    created_at TEXT NOT NULL,
    last_seen_at TEXT
);
CREATE INDEX idx_devices_user ON devices(user_id);

-- Per-AI MCP tokens (wp_…); only the SHA-256 hex is stored.
CREATE TABLE api_tokens (
    id TEXT PRIMARY KEY,
    token_hash TEXT NOT NULL UNIQUE,
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    client_name TEXT NOT NULL,
    scopes TEXT NOT NULL, -- JSON array: ["read"] or ["read","write"]
    created_at TEXT NOT NULL,
    last_used_at TEXT,
    revoked_at TEXT
);
CREATE INDEX idx_api_tokens_user ON api_tokens(user_id);

CREATE TABLE plans (
    user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    plan_json TEXT NOT NULL,
    version INTEGER NOT NULL,
    updated_at TEXT NOT NULL
);

CREATE TABLE sessions (
    id TEXT NOT NULL,
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    workout_key TEXT NOT NULL,
    started_at TEXT NOT NULL,
    ended_at TEXT NOT NULL,
    session_json TEXT NOT NULL,
    PRIMARY KEY (user_id, id)
);
CREATE INDEX idx_sessions_user_ended ON sessions(user_id, ended_at DESC);

-- One row per plan version: every successful write produces exactly one.
CREATE TABLE plan_changes (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    version INTEGER NOT NULL,
    source TEXT NOT NULL CHECK (source IN ('ai', 'app')),
    client_name TEXT,
    summary TEXT NOT NULL,
    before_json TEXT, -- NULL when the change created the first plan
    after_json TEXT NOT NULL,
    rationale TEXT,
    created_at TEXT NOT NULL,
    undone_at TEXT,
    UNIQUE (user_id, version)
);
