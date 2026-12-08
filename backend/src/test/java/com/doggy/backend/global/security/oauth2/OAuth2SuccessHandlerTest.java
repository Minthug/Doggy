package com.doggy.backend.global.security.oauth2;

import com.doggy.backend.domain.user.entity.User;
import com.doggy.backend.global.security.UserPrincipal;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;
import org.springframework.security.oauth2.client.OAuth2AuthorizedClient;
import org.springframework.security.oauth2.client.OAuth2AuthorizedClientService;
import org.springframework.security.oauth2.client.authentication.OAuth2AuthenticationToken;
import org.springframework.test.util.ReflectionTestUtils;
import java.util.Map;
import static org.assertj.core.api.Assertions.*;
import static org.mockito.Mockito.*;

class OAuth2SuccessHandlerTest {
    OAuth2LoginCodeService codes=mock(OAuth2LoginCodeService.class);
    OAuth2AuthorizedClientService clients=mock(OAuth2AuthorizedClientService.class);
    OAuthTokenVault vault=mock(OAuthTokenVault.class);
    SessionOAuth2AuthorizationRequestRepository attempts=mock(SessionOAuth2AuthorizationRequestRepository.class);
    MockHttpServletRequest request=new MockHttpServletRequest();
    MockHttpServletResponse response=new MockHttpServletResponse();
    OAuth2AuthenticationToken auth;
    OAuth2SuccessHandler handler;
    @BeforeEach void setup() {
        User user=User.builder().nickname("oauth").build(); ReflectionTestUtils.setField(user,"id",1L);
        var principal=UserPrincipal.ofOAuth2(user,Map.of("id","provider"));
        auth=new OAuth2AuthenticationToken(principal,principal.getAuthorities(),"google");
        handler=new OAuth2SuccessHandler(codes,clients,vault,attempts);
    }
    @Test void persistsTokensBeforeIssuingAppCodeAndClearsMemoryCache() throws Exception {
        var client=mock(OAuth2AuthorizedClient.class);
        when(attempts.consumeAppChallenge(request)).thenReturn("a".repeat(43));
        when(clients.loadAuthorizedClient("google","1")).thenReturn(client);when(codes.createCode(1L,"a".repeat(43))).thenReturn("one-use-code");
        handler.onAuthenticationSuccess(request,response,auth);
        var order=inOrder(vault,codes,clients);
        order.verify(vault).capture(1L,client);order.verify(codes).createCode(1L,"a".repeat(43));order.verify(clients).removeAuthorizedClient("google","1");
        assertThat(response.getRedirectedUrl()).contains("code=one-use-code").doesNotContain("access_token");
    }
    @Test void missingAppAttemptDoesNotCaptureTokensOrIssueCode() throws Exception {
        handler.onAuthenticationSuccess(request,response,auth);
        assertThat(response.getStatus()).isEqualTo(400);verifyNoInteractions(vault,codes);verify(clients).removeAuthorizedClient("google","1");
    }
    @Test void vaultFailureDoesNotIssueCodeOrExposeProviderTokens() throws Exception {
        var client=mock(OAuth2AuthorizedClient.class);
        when(attempts.consumeAppChallenge(request)).thenReturn("a".repeat(43));when(clients.loadAuthorizedClient("google","1")).thenReturn(client);
        doThrow(new IllegalStateException("private-provider-token")).when(vault).capture(1L,client);
        handler.onAuthenticationSuccess(request,response,auth);
        assertThat(response.getStatus()).isEqualTo(503);assertThat(response.getErrorMessage()).doesNotContain("private-provider-token");
        verifyNoInteractions(codes);verify(clients).removeAuthorizedClient("google","1");
    }
}
