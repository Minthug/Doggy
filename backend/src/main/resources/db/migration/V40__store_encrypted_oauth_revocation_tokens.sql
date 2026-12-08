CREATE TABLE oauth_provider_tokens (
    user_auth_id BIGINT PRIMARY KEY REFERENCES user_auth(id) ON DELETE CASCADE,
    ciphertext TEXT,
    revoked_at TIMESTAMPTZ,
    CHECK ((ciphertext IS NOT NULL) <> (revoked_at IS NOT NULL))
);
