-- FK를 두지 않아 계정 삭제 후에도 재전송할 수 있다.
CREATE TABLE account_erasure_events (
    event_id UUID PRIMARY KEY,
    payload TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    confirmed_at TIMESTAMPTZ
);
CREATE INDEX idx_account_erasure_events_pending ON account_erasure_events(created_at)
    WHERE confirmed_at IS NULL;
