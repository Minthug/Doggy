-- Existing reusable invitations are deliberately expired until an owner renews them.
ALTER TABLE households ADD COLUMN invite_code_expires_at TIMESTAMP WITHOUT TIME ZONE;
ALTER TABLE household_members ADD CONSTRAINT uq_household_member_user UNIQUE (user_id);

CREATE TABLE household_join_requests (
    id BIGSERIAL PRIMARY KEY,
    household_id BIGINT NOT NULL REFERENCES households(id) ON DELETE CASCADE,
    user_id BIGINT NOT NULL UNIQUE REFERENCES users(id) ON DELETE CASCADE,
    created_at TIMESTAMP WITHOUT TIME ZONE NOT NULL,
    expires_at TIMESTAMP WITHOUT TIME ZONE NOT NULL
);
CREATE INDEX idx_household_join_requests_household_expiry
    ON household_join_requests(household_id, expires_at);
