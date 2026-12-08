package com.doggy.backend.global.security.oauth2;

import com.doggy.backend.domain.user.entity.UserAuth;
import com.doggy.backend.global.exception.BusinessException;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.security.oauth2.client.registration.ClientRegistrationRepository;
import org.springframework.stereotype.Component;
import org.springframework.util.LinkedMultiValueMap;
import org.springframework.web.client.RestClient;

import java.time.Instant;
import java.util.Map;

@Component
public class OAuthProviderClient {
    private final RestClient http;
    private final ObjectMapper json;
    private final ClientRegistrationRepository registrations;

    @Autowired
    public OAuthProviderClient(ObjectMapper json, ClientRegistrationRepository registrations) {
        this(httpClient(), json, registrations);
    }

    OAuthProviderClient(RestClient http, ObjectMapper json, ClientRegistrationRepository registrations) {
        this.http = http;
        this.json = json;
        this.registrations = registrations;
    }

    private static RestClient httpClient() {
        var factory = new SimpleClientHttpRequestFactory();
        factory.setConnectTimeout(3_000);
        factory.setReadTimeout(5_000);
        return RestClient.builder().requestFactory(factory).build();
    }

    public OAuthProviderTokens refreshKakao(OAuthProviderTokens tokens) {
        var client = registration("kakao");
        JsonNode result = post("https://kauth.kakao.com/oauth/token", Map.of(
                "grant_type", "refresh_token", "client_id", client.getClientId(), "client_secret", client.getClientSecret(),
                "refresh_token", tokens.refreshToken()), null);
        String access = result.path("access_token").asText("");
        long seconds = result.path("expires_in").asLong(0);
        if (access.isBlank() || seconds <= 0 || seconds > 31_536_000) throw unavailable();
        String refresh = result.path("refresh_token").asText(tokens.refreshToken());
        return new OAuthProviderTokens(access, refresh, Instant.now().getEpochSecond() + seconds);
    }

    public void revoke(UserAuth auth, OAuthProviderTokens tokens) {
        switch (auth.getAuthType()) {
            case KAKAO -> {
                JsonNode result = post("https://kapi.kakao.com/v1/user/unlink", Map.of(), tokens.accessToken());
                if (!auth.getProviderId().equals(result.path("id").asText())) throw unavailable();
            }
            case GOOGLE -> post("https://oauth2.googleapis.com/revoke", Map.of("token",
                    tokens.refreshToken() != null ? tokens.refreshToken() : tokens.accessToken()), null);
            case NAVER -> {
                var client = registration("naver");
                post("https://nid.naver.com/oauth2.0/revoke", Map.of("client_id", client.getClientId(),
                        "client_secret", client.getClientSecret(), "token",
                        tokens.refreshToken() != null ? tokens.refreshToken() : tokens.accessToken(),
                        "token_type_hint", tokens.refreshToken() != null ? "refresh_token" : "access_token"), null);
            }
            default -> throw OAuthTokenVault.reauthentication(auth);
        }
    }

    private org.springframework.security.oauth2.client.registration.ClientRegistration registration(String name) {
        var client = registrations.findByRegistrationId(name);
        if (client == null || client.getClientId().isBlank() || client.getClientSecret() == null || client.getClientSecret().isBlank()) throw unavailable();
        return client;
    }

    private JsonNode post(String endpoint, Map<String, String> fields, String bearer) {
        var form = new LinkedMultiValueMap<String, String>();
        fields.forEach(form::add);
        try {
            var request = http.post().uri(endpoint).contentType(MediaType.APPLICATION_FORM_URLENCODED);
            if (bearer != null) request.headers(headers -> headers.setBearerAuth(bearer));
            return request.body(form).exchange((sent, response) -> {
                byte[] bytes = response.getBody().readNBytes(16_385);
                if (bytes.length > 16_384) throw unavailable();
                JsonNode body = bytes.length == 0 ? json.createObjectNode() : json.readTree(bytes);
                if (body == null || !body.isObject()) throw unavailable();
                if (response.getStatusCode().value() == 200 && !body.has("error") && !body.has("code")) return body;
                String code = body.path("error").asText(body.path("code").asText(""));
                if ((response.getStatusCode().is4xxClientError())
                        && java.util.Set.of("invalid_token", "invalid_grant", "-401").contains(code)) {
                    throw new ReauthenticationRequired();
                }
                throw unavailable();
            });
        } catch (ReauthenticationRequired | BusinessException e) {
            throw e;
        } catch (Exception e) {
            // 제공자의 응답 본문과 토큰은 예외나 로그에 전파하지 않는다.
            throw unavailable();
        }
    }

    static class ReauthenticationRequired extends RuntimeException {
        ReauthenticationRequired() { super("OAuth provider requires reauthentication"); }
    }

    public static BusinessException unavailable() {
        return new BusinessException("소셜 서비스 연결 해제를 확인하지 못했어요. 잠시 후 탈퇴를 다시 시도해주세요.", HttpStatus.SERVICE_UNAVAILABLE);
    }
}
