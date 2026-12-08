package com.doggy.backend.domain.user.service;

import com.doggy.backend.domain.user.dto.DeleteAccountRequest;
import com.doggy.backend.domain.user.entity.User;
import com.doggy.backend.domain.user.entity.UserAuth;
import com.doggy.backend.domain.user.repository.UserAuthRepository;
import com.doggy.backend.domain.user.repository.UserRepository;
import com.doggy.backend.global.exception.BusinessException;
import com.doggy.backend.global.image.AccountImageDeletionService;
import com.doggy.backend.global.image.ImageStorageProperties;
import com.doggy.backend.global.security.oauth2.*;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.condition.EnabledIfEnvironmentVariable;
import org.junit.jupiter.api.io.TempDir;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.jdbc.AutoConfigureTestDatabase;
import org.springframework.boot.test.autoconfigure.orm.jpa.DataJpaTest;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Import;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.security.oauth2.client.OAuth2AuthorizedClient;
import org.springframework.security.oauth2.client.registration.ClientRegistration;
import org.springframework.security.oauth2.core.AuthorizationGrantType;
import org.springframework.security.oauth2.core.OAuth2AccessToken;
import org.springframework.security.oauth2.core.OAuth2RefreshToken;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.util.ReflectionTestUtils;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Instant;
import java.util.List;
import java.util.UUID;

import static org.assertj.core.api.Assertions.*;
import static org.mockito.Mockito.*;

@DataJpaTest(properties="spring.jpa.hibernate.ddl-auto=validate")
@AutoConfigureTestDatabase(replace=AutoConfigureTestDatabase.Replace.NONE)
@Import({AccountDeletionService.class,AccountErasureJournal.class,AccountImageDeletionService.class,
        OAuthUnlinkService.class,OAuthTokenVault.class,OAuthTokenCipher.class,com.doggy.backend.global.config.QueryDslConfig.class,OAuthUnlinkDatabaseTest.Config.class})
@Transactional(propagation=Propagation.NOT_SUPPORTED)
@EnabledIfEnvironmentVariable(named="DOGGY_AUTH_TEST_DB_URL",matches="jdbc:postgresql://(localhost|127\\.0\\.0\\.1):[0-9]+/doggy_auth_tx_test")
class OAuthUnlinkDatabaseTest {
    @TempDir static Path folder;
    @Autowired UserRepository users;
    @Autowired UserAuthRepository auths;
    @Autowired OAuthTokenVault vault;
    @Autowired JdbcTemplate jdbc;
    @Autowired AccountDeletionService deletion;
    @Autowired AccountErasureJournal journal;
    @MockitoBean OAuthProviderClient provider;
    @MockitoBean AccountErasureJournalClient journalClient;

    @TestConfiguration static class Config {
        @Bean ObjectMapper json() { return new ObjectMapper(); }
        @Bean PasswordEncoder encoder() { return new BCryptPasswordEncoder(); }
        @Bean ImageStorageProperties images() throws Exception {
            Files.createDirectories(folder.resolve("images"));
            var result=new ImageStorageProperties();result.getUpload().setDir(folder.resolve("images").toString());return result;
        }
    }
    @DynamicPropertySource static void database(DynamicPropertyRegistry registry) {
        registry.add("spring.datasource.url",()->System.getenv("DOGGY_AUTH_TEST_DB_URL"));
        registry.add("image.upload.dir",()->folder.resolve("images").toString());
        registry.add("spring.datasource.username",()->"doggy");registry.add("spring.datasource.password",()->"doggy");
    }
    UserAuth account(UserAuth.AuthType type) {
        var user=users.save(User.builder().nickname("oauth-delete-test").build());
        return auths.save(UserAuth.builder().user(user).authType(type).email(UUID.randomUUID()+"@example.com").providerId(UUID.randomUUID().toString()).build());
    }
    OAuth2AuthorizedClient client(UserAuth auth, boolean expired) {
        var registration=ClientRegistration.withRegistrationId(auth.getAuthType().name().toLowerCase(java.util.Locale.ROOT))
                .clientId("fake-client").clientSecret("fake-client-secret").authorizationGrantType(AuthorizationGrantType.AUTHORIZATION_CODE)
                .redirectUri("https://local.example/callback").authorizationUri("https://local.example/authorize")
                .tokenUri("https://local.example/token").userInfoUri("https://local.example/user").userNameAttributeName("id").build();
        var now=Instant.now();
        var access=new OAuth2AccessToken(OAuth2AccessToken.TokenType.BEARER,"fake-access-secret",now.minusSeconds(7200),expired?now.minusSeconds(1):now.plusSeconds(3600));
        return new OAuth2AuthorizedClient(registration,auth.getUser().getId().toString(),access,new OAuth2RefreshToken("fake-refresh-secret",now.minusSeconds(7200)));
    }
    long count(String table,String column,long id) { return jdbc.queryForObject("SELECT count(*) FROM "+table+" WHERE "+column+"=?",Long.class,id); }
    void erase(UserAuth auth) { deletion.delete(auth.getUser().getId(),new DeleteAccountRequest("탈퇴",null)); }

    @Test void encryptedTokensAreRemovedAndPostsRemainAfterSuccessfulProviderUnlink() throws Exception {
        var auth=account(UserAuth.AuthType.GOOGLE);long uid=auth.getUser().getId();
        vault.capture(uid,client(auth,false));
        String encrypted=jdbc.queryForObject("SELECT ciphertext FROM oauth_provider_tokens WHERE user_auth_id=?",String.class,auth.getId());
        assertThat(encrypted).doesNotContain("fake-access-secret","fake-refresh-secret");
        long post=jdbc.queryForObject("INSERT INTO community_posts(user_id,type,title,content) VALUES (?,'FOOD_REVIEW','keep','retained body') RETURNING id",Long.class,uid);
        String name="u"+uid+"_"+UUID.randomUUID()+".png";Files.writeString(folder.resolve("images").resolve(name),"dummy photo");
        jdbc.update("INSERT INTO community_post_images(post_id,image_url,display_order) VALUES (?, ?,0)",post,"/images/"+name);
        erase(auth);
        assertThat(users.existsById(uid)).isFalse();assertThat(count("oauth_provider_tokens","user_auth_id",auth.getId())).isZero();
        assertThat(jdbc.queryForObject("SELECT user_id IS NULL AND content='retained body' FROM community_posts WHERE id=?",Boolean.class,post)).isTrue();
        assertThat(Files.exists(folder.resolve("images").resolve(name))).isFalse();
        verify(provider).revoke(argThat(actual -> auth.getId().equals(actual.getId())),any());
    }
    @Test void providerFailurePreservesAccountTokensAndNeverStartsLocalErasure() {
        var auth=account(UserAuth.AuthType.NAVER);long uid=auth.getUser().getId();vault.capture(uid,client(auth,false));
        doThrow(OAuthProviderClient.unavailable()).when(provider).revoke(argThat(actual -> auth.getId().equals(actual.getId())),any());
        assertThatThrownBy(()->erase(auth)).isInstanceOf(BusinessException.class);
        assertThat(users.existsById(uid)).isTrue();assertThat(vault.load(auth)).isPresent();verifyNoInteractions(journalClient);
    }
    @Test void successfulExternalUnlinkSurvivesLocalRollbackAndRetryDoesNotRevokeAgain() {
        var auth=account(UserAuth.AuthType.GOOGLE);long uid=auth.getUser().getId();vault.capture(uid,client(auth,false));
        doThrow(new IllegalStateException("external backup unavailable")).when(journalClient).send(eq("prepare"),any());
        assertThatThrownBy(()->erase(auth)).isInstanceOf(IllegalStateException.class);
        assertThat(users.existsById(uid)).isTrue();assertThat(vault.revoked(auth)).isTrue();assertThat(vault.load(auth)).isEmpty();
        reset(journalClient);erase(auth);
        assertThat(users.existsById(uid)).isFalse();verify(provider,times(1)).revoke(argThat(actual -> auth.getId().equals(actual.getId())),any());
    }
    @Test void rotatedRefreshTokenPersistsIfUnlinkFailsAndUsesNewTokenOnRetry() {
        var auth=account(UserAuth.AuthType.KAKAO);long uid=auth.getUser().getId();vault.capture(uid,client(auth,true));
        var updated=new OAuthProviderTokens("new-access","rotated-refresh",Instant.now().plusSeconds(3600).getEpochSecond());
        when(provider.refreshKakao(any())).thenReturn(updated);doThrow(OAuthProviderClient.unavailable()).when(provider).revoke(argThat(actual -> auth.getId().equals(actual.getId())),eq(updated));
        assertThatThrownBy(()->erase(auth)).isInstanceOf(BusinessException.class);
        assertThat(vault.load(auth).orElseThrow().refreshToken()).isEqualTo("rotated-refresh");
        doNothing().when(provider).revoke(argThat(actual -> auth.getId().equals(actual.getId())),eq(updated));erase(auth);
        verify(provider,times(1)).refreshKakao(any());assertThat(users.existsById(uid)).isFalse();
    }
    @Test void historicAccountsNeedReauthenticationAndCannotRevokeSomebodyElsesClient() {
        var auth=account(UserAuth.AuthType.GOOGLE);long uid=auth.getUser().getId();
        assertThatThrownBy(()->erase(auth)).isInstanceOfSatisfying(BusinessException.class,e->assertThat(e.getStatus().value()).isEqualTo(409));
        var other=account(UserAuth.AuthType.GOOGLE);
        assertThatThrownBy(()->vault.capture(uid,client(other,false))).isInstanceOf(IllegalArgumentException.class);
        assertThat(users.existsById(uid)).isTrue();verifyNoInteractions(provider,journalClient);
    }
    @Test void replayErasesRestoredTokensWithoutContactingProviderAgain() {
        var auth=account(UserAuth.AuthType.GOOGLE);long uid=auth.getUser().getId();vault.capture(uid,client(auth,false));
        var record=new AccountErasureRecord(UUID.randomUUID().toString(),uid,journal.createdMicros(uid),Instant.now().toString(),null,null,null,List.of());
        ReflectionTestUtils.setField(deletion,"restoring",true);
        try { deletion.deleteRestoredAccount(record); }
        finally { ReflectionTestUtils.setField(deletion,"restoring",false); }
        assertThat(users.existsById(uid)).isFalse();assertThat(count("oauth_provider_tokens","user_auth_id",auth.getId())).isZero();verifyNoInteractions(provider,journalClient);
    }
}
