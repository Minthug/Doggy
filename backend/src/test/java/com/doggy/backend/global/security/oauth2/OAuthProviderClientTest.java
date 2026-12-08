package com.doggy.backend.global.security.oauth2;

import com.doggy.backend.domain.user.entity.UserAuth;
import com.doggy.backend.global.exception.BusinessException;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpMethod;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.security.oauth2.client.registration.ClientRegistration;
import org.springframework.security.oauth2.client.registration.InMemoryClientRegistrationRepository;
import org.springframework.security.oauth2.core.AuthorizationGrantType;
import org.springframework.test.web.client.MockRestServiceServer;
import org.springframework.web.client.RestClient;
import java.time.Instant;
import java.util.Map;
import static org.assertj.core.api.Assertions.*;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.*;
import static org.springframework.test.web.client.response.MockRestResponseCreators.*;

class OAuthProviderClientTest {
    MockRestServiceServer server;
    OAuthProviderClient client;
    final OAuthProviderTokens tokens = new OAuthProviderTokens("fake-access", "fake-refresh", Instant.now().plusSeconds(3600).getEpochSecond());
    @BeforeEach void setup() {
        var builder = RestClient.builder(); server = MockRestServiceServer.bindTo(builder).build();
        client = new OAuthProviderClient(builder.build(), new ObjectMapper(), new InMemoryClientRegistrationRepository(registration("naver"), registration("kakao")));
    }
    static ClientRegistration registration(String id) {
        return ClientRegistration.withRegistrationId(id).clientId("fake-client").clientSecret("fake-secret")
                .authorizationGrantType(AuthorizationGrantType.AUTHORIZATION_CODE).redirectUri("https://local.example/callback")
                .authorizationUri("https://local.example/authorize").tokenUri("https://local.example/token")
                .userInfoUri("https://local.example/user").userNameAttributeName("id").build();
    }
    static UserAuth auth(UserAuth.AuthType type) { return UserAuth.builder().authType(type).providerId("1234").build(); }
    @Test void googleRevokesRefreshTokenWithoutPuttingSecretsInUrl() {
        server.expect(requestTo("https://oauth2.googleapis.com/revoke")).andExpect(method(HttpMethod.POST))
                .andExpect(content().contentTypeCompatibleWith(MediaType.APPLICATION_FORM_URLENCODED))
                .andExpect(content().formDataContains(Map.of("token", "fake-refresh"))).andRespond(withSuccess());
        client.revoke(auth(UserAuth.AuthType.GOOGLE), tokens); server.verify();
    }
    @Test void googleFallsBackToAccessToken() {
        server.expect(requestTo("https://oauth2.googleapis.com/revoke")).andExpect(content().formDataContains(Map.of("token", "fake-access"))).andRespond(withSuccess());
        client.revoke(auth(UserAuth.AuthType.GOOGLE), new OAuthProviderTokens(tokens.accessToken(), null, tokens.expiresAt())); server.verify();
    }
    @Test void naverUsesRevocationEndpointAndFormClientCredentials() {
        server.expect(requestTo("https://nid.naver.com/oauth2.0/revoke"))
                .andExpect(content().formDataContains(Map.of("client_id","fake-client","client_secret","fake-secret","token","fake-refresh","token_type_hint","refresh_token")))
                .andRespond(withSuccess());
        client.revoke(auth(UserAuth.AuthType.NAVER), tokens); server.verify();
    }
    @Test void kakaoChecksReturnedProviderIdentity() {
        server.expect(requestTo("https://kapi.kakao.com/v1/user/unlink")).andExpect(header("Authorization", "Bearer fake-access"))
                .andRespond(withSuccess("{\"id\":1234}", MediaType.APPLICATION_JSON));
        client.revoke(auth(UserAuth.AuthType.KAKAO), tokens); server.verify();
    }
    @Test void mismatchedKakaoIdentityDoesNotCountAsSuccess() {
        server.expect(requestTo("https://kapi.kakao.com/v1/user/unlink")).andRespond(withSuccess("{\"id\":999}", MediaType.APPLICATION_JSON));
        assertThatThrownBy(() -> client.revoke(auth(UserAuth.AuthType.KAKAO), tokens)).isInstanceOfSatisfying(BusinessException.class, e -> assertThat(e.getStatus()).isEqualTo(HttpStatus.SERVICE_UNAVAILABLE));
    }
    @Test void refreshPreservesRefreshTokenIfProviderDoesNotRotateIt() {
        server.expect(requestTo("https://kauth.kakao.com/oauth/token"))
                .andExpect(content().formDataContains(Map.of("grant_type","refresh_token","refresh_token","fake-refresh","client_id","fake-client")))
                .andRespond(withSuccess("{\"access_token\":\"new-access\",\"expires_in\":3600}", MediaType.APPLICATION_JSON));
        var updated = client.refreshKakao(tokens);
        assertThat(updated.accessToken()).isEqualTo("new-access"); assertThat(updated.refreshToken()).isEqualTo("fake-refresh"); server.verify();
    }
    @Test void invalidTokenRequiresReauthentication() {
        server.expect(requestTo("https://oauth2.googleapis.com/revoke")).andRespond(withBadRequest().body("{\"error\":\"invalid_token\"}").contentType(MediaType.APPLICATION_JSON));
        assertThatThrownBy(() -> client.revoke(auth(UserAuth.AuthType.GOOGLE), tokens)).isInstanceOf(OAuthProviderClient.ReauthenticationRequired.class);
    }
    @Test void outageAndProviderBodyAreNotExposedToUser() {
        server.expect(requestTo("https://oauth2.googleapis.com/revoke")).andRespond(withServerError().body("fake-private-token-provider-error"));
        assertThatThrownBy(() -> client.revoke(auth(UserAuth.AuthType.GOOGLE), tokens)).isInstanceOf(BusinessException.class).hasMessageNotContaining("fake-private-token");
    }
    @Test void successStatusWithErrorPayloadIsRejected() {
        server.expect(requestTo("https://oauth2.googleapis.com/revoke")).andRespond(withSuccess("{\"error\":\"server_error\"}", MediaType.APPLICATION_JSON));
        assertThatThrownBy(() -> client.revoke(auth(UserAuth.AuthType.GOOGLE), tokens)).isInstanceOf(BusinessException.class);
    }
}
