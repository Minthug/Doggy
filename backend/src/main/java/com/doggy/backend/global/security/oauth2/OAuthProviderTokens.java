package com.doggy.backend.global.security.oauth2;

import java.time.Instant;

public record OAuthProviderTokens(String accessToken, String refreshToken, long expiresAt) {
    public OAuthProviderTokens {
        if (accessToken == null || accessToken.isBlank() || accessToken.length() > 16_384
                || (refreshToken != null && (refreshToken.isBlank() || refreshToken.length() > 16_384)) || expiresAt <= 0) {
            throw new IllegalArgumentException("Invalid OAuth provider tokens");
        }
    }
    public boolean accessExpired() { return expiresAt <= Instant.now().plusSeconds(30).getEpochSecond(); }
    @Override public String toString() { return "OAuthProviderTokens[REDACTED]"; }
}
