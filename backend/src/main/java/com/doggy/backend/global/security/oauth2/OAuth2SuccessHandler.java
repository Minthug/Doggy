package com.doggy.backend.global.security.oauth2;

import com.doggy.backend.global.security.UserPrincipal;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import lombok.RequiredArgsConstructor;
import org.springframework.security.core.Authentication;
import org.springframework.security.web.authentication.SimpleUrlAuthenticationSuccessHandler;
import org.springframework.stereotype.Component;

import java.io.IOException;

@Component
@RequiredArgsConstructor
public class OAuth2SuccessHandler extends SimpleUrlAuthenticationSuccessHandler {

    private final OAuth2LoginCodeService loginCodeService;
    private final org.springframework.security.oauth2.client.OAuth2AuthorizedClientService authorizedClients;
    private final OAuthTokenVault vault;
    private final SessionOAuth2AuthorizationRequestRepository authorizationRequestRepository;

    @Override
    public void onAuthenticationSuccess(HttpServletRequest request,
                                        HttpServletResponse response,
                                        Authentication authentication) throws IOException {
        UserPrincipal principal = (UserPrincipal) authentication.getPrincipal();

        String registration = ((org.springframework.security.oauth2.client.authentication.OAuth2AuthenticationToken) authentication).getAuthorizedClientRegistrationId();
        try {
            String challenge = authorizationRequestRepository.consumeAppChallenge(request);
            if (challenge == null) {
                response.sendError(HttpServletResponse.SC_BAD_REQUEST, "OAuth2 앱 로그인 요청이 없습니다");
                return;
            }
            var client = authorizedClients.loadAuthorizedClient(registration, principal.getName());
            if (client == null) throw new IllegalStateException("OAuth authorized client missing");
            vault.capture(principal.getId(), client);
            String code = loginCodeService.createCode(principal.getId(), challenge);
            getRedirectStrategy().sendRedirect(request, response, "doggy://auth/callback?code=" + code + "&challenge=" + challenge);
        } catch (com.doggy.backend.global.exception.BusinessException e) {
            response.sendError(e.getStatus().value(), e.getMessage());
        } catch (RuntimeException e) {
            response.sendError(HttpServletResponse.SC_SERVICE_UNAVAILABLE, "소셜 로그인 처리에 실패했어요. 다시 시도해주세요.");
        } finally {
            authorizedClients.removeAuthorizedClient(registration, principal.getName());
        }
    }
}
