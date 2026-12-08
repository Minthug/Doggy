package com.doggy.backend.global.security.oauth2;

import com.doggy.backend.domain.user.entity.UserAuth;
import com.doggy.backend.domain.user.repository.UserAuthRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

import java.util.ArrayList;
import java.util.List;

@Service
@RequiredArgsConstructor
public class OAuthUnlinkService {
    private final UserAuthRepository auths;
    private final OAuthTokenVault vault;
    private final OAuthProviderClient provider;

    private record Link(UserAuth auth, OAuthProviderTokens tokens) {}

    @Transactional(propagation = Propagation.MANDATORY)
    public void unlink(Long userId) {
        List<Link> pending = new ArrayList<>();
        for (UserAuth auth : auths.findAllByUser_IdOrderByIdAsc(userId)) {
            if (auth.getAuthType() == UserAuth.AuthType.LOCAL || vault.revoked(auth)) continue;
            if (auth.getAuthType() == UserAuth.AuthType.APPLE) throw OAuthTokenVault.reauthentication(auth);
            var tokens = vault.load(auth).orElseThrow(() -> OAuthTokenVault.reauthentication(auth));
            if (tokens.accessExpired() && tokens.refreshToken() == null) throw OAuthTokenVault.reauthentication(auth);
            pending.add(new Link(auth, tokens));
        }
        for (Link link : pending) {
            UserAuth auth = link.auth();
            OAuthProviderTokens tokens = link.tokens();
            boolean refreshed = false;
            try {
                if (auth.getAuthType() == UserAuth.AuthType.KAKAO && tokens.accessExpired()) {
                    tokens = provider.refreshKakao(tokens);
                    vault.saveRefreshed(auth, tokens);
                    refreshed = true;
                }
                try { provider.revoke(auth, tokens); }
                catch (OAuthProviderClient.ReauthenticationRequired e) {
                    if (auth.getAuthType() != UserAuth.AuthType.KAKAO || refreshed || tokens.refreshToken() == null) throw e;
                    tokens = provider.refreshKakao(tokens);
                    vault.saveRefreshed(auth, tokens);
                    provider.revoke(auth, tokens);
                }
                vault.markRevoked(auth);
            } catch (OAuthProviderClient.ReauthenticationRequired e) {
                throw OAuthTokenVault.reauthentication(auth);
            }
        }
    }
}
