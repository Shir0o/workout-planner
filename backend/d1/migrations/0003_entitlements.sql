-- Pro entitlements, held AI edits and account recovery codes.

-- One row per user. Facts only: the effective tier is resolved from these
-- timestamps at read time so an expired row can never report Pro.
CREATE TABLE entitlements (
    user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    trial_started_at TEXT,
    trial_ends_at TEXT,
    pro_until TEXT,
    source TEXT NOT NULL DEFAULT 'none',
    updated_at TEXT NOT NULL
);

-- MCP writes attempted without Pro are stored here and can be applied after
-- upgrading (docs/spec/ARCHIVE.md section 7, screen 7i).
CREATE TABLE held_edits (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    client_name TEXT NOT NULL,
    tool TEXT NOT NULL,
    input_json TEXT NOT NULL,
    summary TEXT NOT NULL,
    rationale TEXT NOT NULL,
    created_at TEXT NOT NULL,
    applied_at TEXT,
    dismissed_at TEXT
);
CREATE INDEX idx_held_edits_user ON held_edits(user_id, created_at);

-- A recovery code lets a user attach a new device to the same account, which
-- is what store restore needs until real sign-in lands (issue #34).
CREATE TABLE recovery_codes (
    code_hash TEXT PRIMARY KEY,
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    created_at TEXT NOT NULL,
    last_used_at TEXT
);
CREATE INDEX idx_recovery_codes_user ON recovery_codes(user_id);
