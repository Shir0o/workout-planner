-- 0001_initial_schema.sql
-- D1 Migration for Workout Planner MCP Relay

CREATE TABLE IF NOT EXISTS users (
    id TEXT PRIMARY KEY,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS api_tokens (
    token_hash TEXT PRIMARY KEY,
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    client_name TEXT NOT NULL,
    scopes TEXT NOT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    last_used_at TIMESTAMP,
    is_revoked INTEGER DEFAULT 0
);
CREATE INDEX IF NOT EXISTS idx_api_tokens_user ON api_tokens(user_id);

CREATE TABLE IF NOT EXISTS user_plans (
    user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    plan_json TEXT NOT NULL,
    current_week INTEGER NOT NULL DEFAULT 1,
    total_weeks INTEGER NOT NULL DEFAULT 12,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS workout_sessions (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    workout_key TEXT NOT NULL,
    completed_at TIMESTAMP NOT NULL,
    duration_minutes INTEGER,
    volume_kg REAL NOT NULL,
    completed_sets INTEGER NOT NULL,
    total_sets INTEGER NOT NULL,
    session_json TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_sessions_user_date ON workout_sessions(user_id, completed_at DESC);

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
