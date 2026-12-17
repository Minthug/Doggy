ALTER TABLE walk_locations
    ADD COLUMN accuracy_meters DOUBLE PRECISION CHECK (accuracy_meters >= 0),
    ADD COLUMN recorded_at TIMESTAMPTZ,
    ADD COLUMN proximity_eligible BOOLEAN NOT NULL DEFAULT TRUE;

CREATE TABLE walk_proximity_states (
    session_a_id BIGINT NOT NULL REFERENCES walk_sessions(id) ON DELETE CASCADE,
    session_b_id BIGINT NOT NULL REFERENCES walk_sessions(id) ON DELETE CASCADE,
    inside BOOLEAN NOT NULL DEFAULT FALSE,
    pending_at TIMESTAMPTZ,
    fix_a_at TIMESTAMPTZ,
    fix_b_at TIMESTAMPTZ,
    last_seen_at TIMESTAMPTZ NOT NULL,
    PRIMARY KEY (session_a_id, session_b_id),
    CHECK (session_a_id < session_b_id)
);
CREATE INDEX idx_walk_proximity_states_b ON walk_proximity_states(session_b_id);
