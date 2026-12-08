package com.doggy.backend.global.security.oauth2;

import com.doggy.backend.domain.user.repository.UserAuthRepository;
import com.doggy.backend.domain.user.entity.UserAuth;
import com.doggy.backend.domain.user.service.AccountErasureJournalClient;
import com.doggy.backend.global.fcm.FcmService;
import com.doggy.backend.global.weather.WeatherService;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.sun.net.httpserver.HttpServer;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.condition.EnabledIfEnvironmentVariable;
import org.junit.jupiter.api.io.TempDir;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Import;
import org.springframework.context.annotation.Primary;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.mock.web.MockHttpSession;
import org.springframework.security.oauth2.client.OAuth2AuthorizedClientService;
import org.springframework.security.oauth2.client.registration.ClientRegistrationRepository;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.client.MockRestServiceServer;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.web.client.RestClient;
import org.springframework.web.util.UriComponentsBuilder;

import java.net.InetSocketAddress;
import java.net.URLDecoder;
import java.nio.charset.StandardCharsets;
import java.nio.file.Path;
import java.security.MessageDigest;
import java.util.Base64;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.atomic.AtomicInteger;

import static org.assertj.core.api.Assertions.*;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.*;
import static org.springframework.test.web.client.response.MockRestResponseCreators.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest(properties={"batch.kakao.enabled=false","batch.public-data.enabled=false","weather.marking-rain.enabled=false",
        "fcm.credentials-path=file:/nonexistent-oauth-test.json","FCM_CREDENTIALS_BASE64="})
@AutoConfigureMockMvc
@Import(OAuthWithdrawalFlowTest.Config.class)
@EnabledIfEnvironmentVariable(named="DOGGY_AUTH_TEST_DB_URL",matches="jdbc:postgresql://(localhost|127\\.0\\.0\\.1):[0-9]+/doggy_auth_tx_test")
class OAuthWithdrawalFlowTest {
    @TempDir static Path folder;
    static HttpServer providerServer;
    static String providerId="flow-"+UUID.randomUUID();
    static AtomicInteger tokenRequests=new AtomicInteger(),userRequests=new AtomicInteger();
    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired JdbcTemplate jdbc;
    @Autowired UserAuthRepository auths;
    @Autowired OAuth2AuthorizedClientService authorizedClients;
    @Autowired Fixture fixture;
    @MockitoBean AccountErasureJournalClient journal;
    @MockitoBean FcmService fcm;
    @MockitoBean WeatherService weather;

    record Fixture(OAuthProviderClient client,MockRestServiceServer server) {}
    @TestConfiguration static class Config {
        @Bean Fixture fixture(ObjectMapper json,ClientRegistrationRepository registrations) {
            var builder=RestClient.builder();var server=MockRestServiceServer.bindTo(builder).build();
            return new Fixture(new OAuthProviderClient(builder.build(),json,registrations),server);
        }
        @Bean @Primary OAuthProviderClient simulatedUnlink(Fixture fixture) { return fixture.client(); }
    }
    @DynamicPropertySource static void properties(DynamicPropertyRegistry registry) throws Exception {
        providerServer=HttpServer.create(new InetSocketAddress("127.0.0.1",0),0);
        providerServer.createContext("/token",exchange->{
            tokenRequests.incrementAndGet();exchange.getRequestBody().readAllBytes();
            byte[] body="{\"access_token\":\"access-flow-secret\",\"refresh_token\":\"refresh-flow-secret\",\"token_type\":\"Bearer\",\"expires_in\":3600,\"scope\":\"profile email\"}".getBytes(StandardCharsets.UTF_8);
            exchange.getResponseHeaders().set("Content-Type","application/json");exchange.sendResponseHeaders(200,body.length);exchange.getResponseBody().write(body);exchange.close();
        });
        providerServer.createContext("/user",exchange->{
            userRequests.incrementAndGet();byte[] body=("{\"sub\":\""+providerId+"\",\"name\":\"OAuth flow dummy\",\"email\":\""+providerId+"@example.com\"}").getBytes(StandardCharsets.UTF_8);
            exchange.getResponseHeaders().set("Content-Type","application/json");exchange.sendResponseHeaders(200,body.length);exchange.getResponseBody().write(body);exchange.close();
        });
        providerServer.start();String base="http://127.0.0.1:"+providerServer.getAddress().getPort();
        registry.add("spring.datasource.url",()->System.getenv("DOGGY_AUTH_TEST_DB_URL"));registry.add("spring.datasource.username",()->"doggy");registry.add("spring.datasource.password",()->"doggy");
        registry.add("image.upload.dir",()->folder.resolve("images").toString());
        registry.add("spring.security.oauth2.client.provider.google.authorization-uri",()->base+"/authorize");
        registry.add("spring.security.oauth2.client.provider.google.token-uri",()->base+"/token");
        registry.add("spring.security.oauth2.client.provider.google.user-info-uri",()->base+"/user");
        registry.add("spring.security.oauth2.client.registration.google.scope",()->"profile,email");
        registry.add("spring.security.oauth2.client.registration.google.redirect-uri",()->"http://localhost/login/oauth2/code/google");
    }
    @AfterAll static void stopProvider() { if(providerServer!=null)providerServer.stop(0); }
    static String query(String uri,String name) {
        return URLDecoder.decode(UriComponentsBuilder.fromUriString(uri).build().getQueryParams().getFirst(name),StandardCharsets.UTF_8);
    }
    @Test void realSpringOAuthCallbackCapturesTokensAndWithdrawalUnlinksBeforeErasing() throws Exception {
        String verifier="f".repeat(43);
        String challenge=Base64.getUrlEncoder().withoutPadding().encodeToString(MessageDigest.getInstance("SHA-256").digest(verifier.getBytes(StandardCharsets.US_ASCII)));
        var start=mvc.perform(get("/oauth2/authorization/google").param("app_challenge",challenge)).andExpect(status().is3xxRedirection()).andReturn();
        var session=(MockHttpSession)start.getRequest().getSession(false);
        String state=query(start.getResponse().getRedirectedUrl(),"state");
        var callback=mvc.perform(get("/login/oauth2/code/google").session(session).param("state",state).param("code","local-authorization-code"))
                .andExpect(status().is3xxRedirection()).andReturn();
        String redirect=callback.getResponse().getRedirectedUrl();assertThat(redirect).startsWith("doggy://auth/callback?");
        var auth=auths.findByAuthTypeAndProviderId(UserAuth.AuthType.GOOGLE,providerId).orElseThrow();long uid=auth.getUser().getId();
        String encrypted=jdbc.queryForObject("SELECT ciphertext FROM oauth_provider_tokens WHERE user_auth_id=?",String.class,auth.getId());
        assertThat(encrypted).doesNotContain("access-flow-secret","refresh-flow-secret");
        assertThat(authorizedClients.<org.springframework.security.oauth2.client.OAuth2AuthorizedClient>loadAuthorizedClient("google",String.valueOf(uid))).isNull();
        var exchange=mvc.perform(post("/api/auth/oauth2/exchange").contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsString(Map.of("code",query(redirect,"code"),"verifier",verifier)))).andExpect(status().isOk()).andReturn();
        String access=json.readTree(exchange.getResponse().getContentAsString()).path("accessToken").asText();
        var post=mvc.perform(post("/api/community").header("Authorization","Bearer "+access).contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsString(Map.of("type","FOOD_REVIEW","title","OAuth retained post","content","Retained after OAuth withdrawal","productName","Dummy","ratingPercent",50,"reviewSummary","Not a real review"))))
                .andExpect(status().isCreated()).andReturn();
        long pid=json.readTree(post.getResponse().getContentAsString()).path("id").asLong();
        fixture.server().expect(requestTo("https://oauth2.googleapis.com/revoke"))
                .andExpect(org.springframework.test.web.client.match.MockRestRequestMatchers.content().formDataContains(Map.of("token","refresh-flow-secret"))).andRespond(withSuccess());
        mvc.perform(delete("/api/users/me").header("Authorization","Bearer "+access).contentType(MediaType.APPLICATION_JSON)
                .content("{\"confirmation\":\"탈퇴\"}")).andExpect(status().isNoContent());
        fixture.server().verify();assertThat(tokenRequests.get()).isEqualTo(1);assertThat(userRequests.get()).isEqualTo(1);
        assertThat(jdbc.queryForObject("SELECT count(*) FROM users WHERE id=?",Long.class,uid)).isZero();
        assertThat(jdbc.queryForObject("SELECT count(*) FROM oauth_provider_tokens WHERE user_auth_id=?",Long.class,auth.getId())).isZero();
        assertThat(jdbc.queryForObject("SELECT user_id IS NULL AND content='Retained after OAuth withdrawal' FROM community_posts WHERE id=?",Boolean.class,pid)).isTrue();
        mvc.perform(get("/api/users/me").header("Authorization","Bearer "+access)).andExpect(status().isUnauthorized());
    }
}
