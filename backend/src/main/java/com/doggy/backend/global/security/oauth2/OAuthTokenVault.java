package com.doggy.backend.global.security.oauth2;

import com.doggy.backend.domain.user.entity.UserAuth;
import com.doggy.backend.domain.user.repository.UserAuthRepository;
import com.doggy.backend.domain.user.repository.UserRepository;
import com.doggy.backend.global.exception.BusinessException;
import com.fasterxml.jackson.databind.ObjectMapper;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.oauth2.client.OAuth2AuthorizedClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

import java.util.Optional;

@Service
@RequiredArgsConstructor
public class OAuthTokenVault {
    private final JdbcTemplate jdbc;
    private final ObjectMapper json;
    private final OAuthTokenCipher cipher;
    private final UserRepository users;
    private final UserAuthRepository auths;

    private String context(UserAuth auth) { return auth.getId() + ":" + auth.getAuthType() + ":" + auth.getProviderId(); }

    @Transactional
    public void capture(Long userId, OAuth2AuthorizedClient client) {
        if (!String.valueOf(userId).equals(client.getPrincipalName())) throw new IllegalArgumentException("OAuth principal mismatch");
        users.findByIdForUpdate(userId).orElseThrow(() -> BusinessException.unauthorized("로그인이 필요합니다"));
        var type = UserAuth.AuthType.valueOf(client.getClientRegistration().getRegistrationId().toUpperCase(java.util.Locale.ROOT));
        var auth = auths.findByUser_IdAndAuthTypeIn(userId, java.util.List.of(type)).orElseThrow();
        String refresh = client.getRefreshToken() == null ? null : client.getRefreshToken().getTokenValue();
        if (refresh == null) {
            try { refresh = load(auth).map(OAuthProviderTokens::refreshToken).orElse(null); }
            catch (BusinessException ignored) { /* 새 로그인의 검증된 토큰으로 손실된 암호화 정보를 교체한다. */ }
        }
        var access = client.getAccessToken();
        if (access.getExpiresAt() == null) throw new IllegalStateException("OAuth token expiry missing");
        save(auth, new OAuthProviderTokens(access.getTokenValue(), refresh, access.getExpiresAt().getEpochSecond()));
    }

    public boolean revoked(UserAuth auth) {
        return Boolean.TRUE.equals(jdbc.queryForObject("SELECT EXISTS(SELECT 1 FROM oauth_provider_tokens WHERE user_auth_id = ? AND revoked_at IS NOT NULL)", Boolean.class, auth.getId()));
    }

    public Optional<OAuthProviderTokens> load(UserAuth auth) {
        var rows = jdbc.queryForList("SELECT ciphertext FROM oauth_provider_tokens WHERE user_auth_id = ? AND ciphertext IS NOT NULL", String.class, auth.getId());
        if (rows.isEmpty()) return Optional.empty();
        try { return Optional.of(json.readValue(cipher.decrypt(context(auth), rows.getFirst()), OAuthProviderTokens.class)); }
        catch (Exception e) { throw reauthentication(auth); }
    }

    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public void saveRefreshed(UserAuth auth, OAuthProviderTokens tokens) { save(auth, tokens); }

    private void save(UserAuth auth, OAuthProviderTokens tokens) {
        try {
            String encrypted = cipher.encrypt(context(auth), json.writeValueAsString(tokens));
            jdbc.update("INSERT INTO oauth_provider_tokens(user_auth_id, ciphertext) VALUES (?, ?) ON CONFLICT(user_auth_id) DO UPDATE SET ciphertext = EXCLUDED.ciphertext, revoked_at = NULL", auth.getId(), encrypted);
        } catch (java.io.IOException e) { throw new IllegalStateException("OAuth token encoding failed"); }
    }

    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public void markRevoked(UserAuth auth) {
        // 외부 연결 해제는 DB 롤백으로 되돌릴 수 없어 재시도 시 중복 호출하지 않도록 확정한다.
        if (jdbc.update("UPDATE oauth_provider_tokens SET ciphertext = NULL, revoked_at = CURRENT_TIMESTAMP WHERE user_auth_id = ?", auth.getId()) != 1) {
            throw new IllegalStateException("OAuth revocation receipt missing");
        }
    }

    public static BusinessException reauthentication(UserAuth auth) {
        String provider = switch (auth.getAuthType()) {
            case KAKAO -> "카카오"; case GOOGLE -> "구글"; case NAVER -> "네이버"; default -> "기존 소셜 계정";
        };
        return new BusinessException(provider + "로 다시 로그인한 후 회원 탈퇴를 다시 진행해주세요.", HttpStatus.CONFLICT);
    }
}
