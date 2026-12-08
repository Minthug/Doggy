package com.doggy.backend.global.security.oauth2;

import com.doggy.backend.domain.user.entity.UserAuth;
import com.doggy.backend.domain.user.repository.UserAuthRepository;
import com.doggy.backend.global.exception.BusinessException;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;
import java.time.Instant;
import java.util.List;
import java.util.Optional;
import static org.assertj.core.api.Assertions.*;
import static org.mockito.Mockito.*;

class OAuthUnlinkServiceTest {
    UserAuthRepository auths;
    OAuthTokenVault vault;
    OAuthProviderClient provider;
    OAuthUnlinkService service;
    OAuthProviderTokens valid = new OAuthProviderTokens("access", "refresh", Instant.now().plusSeconds(3600).getEpochSecond());
    @BeforeEach void setup() {
        auths=mock(UserAuthRepository.class);vault=mock(OAuthTokenVault.class);provider=mock(OAuthProviderClient.class);
        service=new OAuthUnlinkService(auths,vault,provider);
    }
    UserAuth link(UserAuth.AuthType type, OAuthProviderTokens tokens) {
        var auth=UserAuth.builder().authType(type).providerId("1234").build();
        when(auths.findAllByUser_IdOrderByIdAsc(1L)).thenReturn(List.of(auth));
        when(vault.load(auth)).thenReturn(Optional.of(tokens));
        return auth;
    }
    @Test void localAccountsNeverCallProvider() {
        var local=UserAuth.builder().authType(UserAuth.AuthType.LOCAL).build();
        when(auths.findAllByUser_IdOrderByIdAsc(1L)).thenReturn(List.of(local));
        service.unlink(1L); verifyNoInteractions(vault,provider);
    }
    @Test void missingTokensBlockBeforeAnyProviderIsRevoked() {
        var first=UserAuth.builder().authType(UserAuth.AuthType.GOOGLE).providerId("first").build();
        var second=UserAuth.builder().authType(UserAuth.AuthType.NAVER).providerId("second").build();
        when(auths.findAllByUser_IdOrderByIdAsc(1L)).thenReturn(List.of(first,second));
        when(vault.load(first)).thenReturn(Optional.of(valid));
        assertThatThrownBy(() -> service.unlink(1L)).isInstanceOfSatisfying(BusinessException.class, e -> assertThat(e.getStatus()).isEqualTo(HttpStatus.CONFLICT));
        verifyNoInteractions(provider);
    }
    @Test void expiredAccessWithoutRefreshRequiresLogin() {
        link(UserAuth.AuthType.GOOGLE,new OAuthProviderTokens("expired",null,1));
        assertThatThrownBy(() -> service.unlink(1L)).isInstanceOf(BusinessException.class);
        verifyNoInteractions(provider);
    }
    @Test void kakaoRefreshIsSavedBeforeUnlinkAndOnlyThenConfirmed() {
        var expired=new OAuthProviderTokens("old","refresh",1);
        var auth=link(UserAuth.AuthType.KAKAO,expired);
        when(provider.refreshKakao(expired)).thenReturn(valid);
        service.unlink(1L);
        var order=inOrder(provider,vault);
        order.verify(provider).refreshKakao(expired);order.verify(vault).saveRefreshed(auth,valid);
        order.verify(provider).revoke(auth,valid);order.verify(vault).markRevoked(auth);
    }
    @Test void invalidKakaoAccessRefreshesOnceAndRetries() {
        var auth=link(UserAuth.AuthType.KAKAO,valid);
        var updated=new OAuthProviderTokens("new","rotated",valid.expiresAt());
        doThrow(new OAuthProviderClient.ReauthenticationRequired()).when(provider).revoke(auth,valid);
        when(provider.refreshKakao(valid)).thenReturn(updated);
        service.unlink(1L);
        verify(vault).saveRefreshed(auth,updated);verify(provider).revoke(auth,updated);verify(vault).markRevoked(auth);
    }
    @Test void confirmedUnlinkIsNotCalledAgainAfterLocalRollback() {
        var auth=UserAuth.builder().authType(UserAuth.AuthType.GOOGLE).build();
        when(auths.findAllByUser_IdOrderByIdAsc(1L)).thenReturn(List.of(auth));when(vault.revoked(auth)).thenReturn(true);
        service.unlink(1L);verify(vault,never()).load(any());verifyNoInteractions(provider);
    }
    @Test void providerFailureNeverConfirmsUnlink() {
        var auth=link(UserAuth.AuthType.NAVER,valid);
        doThrow(OAuthProviderClient.unavailable()).when(provider).revoke(auth,valid);
        assertThatThrownBy(() -> service.unlink(1L)).isInstanceOf(BusinessException.class);
        verify(vault,never()).markRevoked(any());
    }
}
