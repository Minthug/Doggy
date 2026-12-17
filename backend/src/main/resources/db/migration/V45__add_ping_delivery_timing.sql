CREATE TABLE walk_ping_deliveries (
    encounter_id VARCHAR(36) PRIMARY KEY,
    recipient_user_id BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    session_id BIGINT NOT NULL REFERENCES walk_sessions(id) ON DELETE CASCADE,
    detected_at TIMESTAMPTZ NOT NULL,
    push_started_at TIMESTAMPTZ,
    push_finished_at TIMESTAMPTZ,
    push_status VARCHAR(24) NOT NULL DEFAULT 'pending'
);
CREATE INDEX idx_ping_deliveries_recipient ON walk_ping_deliveries(recipient_user_id, detected_at);
CREATE TABLE walk_ping_receipts (
    encounter_id VARCHAR(36) NOT NULL REFERENCES walk_ping_deliveries(encounter_id) ON DELETE CASCADE,
    source VARCHAR(24) NOT NULL,
    outcome VARCHAR(24) NOT NULL,
    received_at TIMESTAMPTZ NOT NULL,
    finished_at TIMESTAMPTZ NOT NULL,
    processing_ms BIGINT NOT NULL CHECK (processing_ms >= 0 AND processing_ms <= 300000),
    acknowledged_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (encounter_id, source, outcome)
);
