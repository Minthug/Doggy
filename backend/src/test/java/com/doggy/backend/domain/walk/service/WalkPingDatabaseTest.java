package com.doggy.backend.domain.walk.service;

import com.doggy.backend.domain.user.entity.User;
import com.doggy.backend.domain.user.repository.UserRepository;
import com.doggy.backend.domain.walk.entity.*;
import com.doggy.backend.domain.walk.repository.*;
import com.doggy.backend.global.config.QueryDslConfig;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.condition.EnabledIfEnvironmentVariable;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.jdbc.AutoConfigureTestDatabase;
import org.springframework.boot.test.autoconfigure.orm.jpa.DataJpaTest;
import org.springframework.context.annotation.Import;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionTemplate;
import java.time.LocalDateTime;
import java.util.concurrent.*;
import static org.assertj.core.api.Assertions.*;

@DataJpaTest(properties = "spring.jpa.hibernate.ddl-auto=validate")
@AutoConfigureTestDatabase(replace = AutoConfigureTestDatabase.Replace.NONE)
@Import({QueryDslConfig.class, WalkPingService.class})
@EnabledIfEnvironmentVariable(named = "DOGGY_AUTH_TEST_DB_URL", matches = "jdbc:postgresql://(localhost|127\\.0\\.0\\.1):[0-9]+/doggy_auth_tx_test")
class WalkPingDatabaseTest {
    @DynamicPropertySource static void database(DynamicPropertyRegistry p) {
        p.add("spring.datasource.url", () -> System.getenv("DOGGY_AUTH_TEST_DB_URL"));
        p.add("spring.datasource.username", () -> "doggy");
        p.add("spring.datasource.password", () -> "doggy");
    }
    @Autowired WalkPingLogRepository logs;
    @Autowired WalkLocationRepository locations;
    @Autowired WalkSessionRepository sessions;
    @Autowired UserRepository users;
    @Autowired JdbcTemplate jdbc;
    @Autowired PlatformTransactionManager manager;
    @Autowired WalkPingService service;
    @Autowired com.doggy.backend.domain.dog.repository.DogRepository dogs;
    @org.springframework.test.context.bean.override.mockito.MockitoBean
    com.doggy.backend.global.fcm.PingDeliveryService delivery;

    @Test void bothRecipientsRecoverSameAlertFromNextLocationResponseWithoutNewClaim() {
        var now = LocalDateTime.now();
        var firstUser = users.saveAndFlush(User.builder().nickname("first").build());
        var secondUser = users.saveAndFlush(User.builder().nickname("second").build());
        var first = sessions.saveAndFlush(WalkSession.builder().user(firstUser).startedAt(now).build());
        var second = sessions.saveAndFlush(WalkSession.builder().user(secondUser).startedAt(now).build());
        first.setDogs(java.util.List.of(dogs.saveAndFlush(com.doggy.backend.domain.dog.entity.Dog.builder().user(firstUser).name("보리").build())));
        second.setDogs(java.util.List.of(dogs.saveAndFlush(com.doggy.backend.domain.dog.entity.Dog.builder().user(secondUser).name("구름").build())));
        sessions.flush();
        assertThat(service.updateLocationAndPing(firstUser.getId(), first.getId(), 0, -140, 2)).isEmpty();
        var detected = service.updateLocationAndPing(secondUser.getId(), second.getId(), 0.0001, -140, 2);
        var recovered = service.updateLocationAndPing(firstUser.getId(), first.getId(), 0, -140, 2);
        var repeated = service.updateLocationAndPing(secondUser.getId(), second.getId(), 0.0001, -140, 2);
        assertThat(detected).hasSize(1);
        assertThat(recovered).hasSize(1);
        assertThat(repeated).isEqualTo(detected);
        assertThat(recovered.getFirst().recipientUserId()).isEqualTo(firstUser.getId());
        assertThat(recovered.getFirst().encounterId()).isNotEqualTo(detected.getFirst().encounterId());
        var sent = org.mockito.ArgumentCaptor.forClass(com.doggy.backend.domain.walk.dto.WalkPingAlert.class);
        org.mockito.Mockito.verify(delivery, org.mockito.Mockito.times(2)).sendAfterCommit(org.mockito.ArgumentMatchers.isNull(), sent.capture(), org.mockito.ArgumentMatchers.eq(true));
        assertThat(sent.getAllValues()).containsExactlyInAnyOrder(detected.getFirst(), recovered.getFirst());
        jdbc.update("UPDATE walk_ping_logs SET pinged_at = ? WHERE session_a_id = ? AND session_b_id = ?", now.minusSeconds(31), first.getId(), second.getId());
        // Native update 이후 영속성 캐시도 비워 실제 만료 조회를 확인한다.
        assertThat(service.updateLocationAndPing(firstUser.getId(), first.getId(), 0, -140, 2)).isEmpty();
    }

    @Test void nearbyQueryExcludesOutsideRadiusOldAndPausedLocations() {
        var now = LocalDateTime.now();
        var user = users.saveAndFlush(User.builder().nickname("proximity-test").build());
        var near = sessions.saveAndFlush(WalkSession.builder().user(user).startedAt(now).build());
        var far = sessions.saveAndFlush(WalkSession.builder().user(user).startedAt(now).build());
        var stale = sessions.saveAndFlush(WalkSession.builder().user(user).startedAt(now).build());
        var paused = sessions.saveAndFlush(WalkSession.builder().user(user).startedAt(now).build());
        paused.pause(now);
        sessions.saveAndFlush(paused);
        for (var walk : new WalkSession[]{near, far, stale, paused}) {
            locations.saveAndFlush(WalkLocation.builder().walkSession(walk).lat(walk == far ? 0.0006 : 0.0004).lng(-140.0).build());
        }
        jdbc.update("UPDATE walk_locations SET updated_at = ? WHERE walk_session_id = ?", now.minusSeconds(61), stale.getId());
        assertThat(locations.findNearby(-1L, 0, -140, 50, now.minusSeconds(60)))
                .extracting(w -> w.getWalkSession().getId()).containsExactly(near.getId());
        assertThat(locations.findNearby(near.getId(), 0, -140, 50, now.minusSeconds(60))).isEmpty();
    }

    @Test
    @Transactional(propagation = Propagation.NOT_SUPPORTED)
    void simultaneousPairClaimsProduceOneWinnerAndCanNotifyAgainAfterCooldown() throws Exception {
        var tx = new TransactionTemplate(manager);
        var user = tx.execute(s -> users.saveAndFlush(User.builder().nickname("concurrent-ping").build()));
        var a = tx.execute(s -> sessions.saveAndFlush(WalkSession.builder().user(user).startedAt(LocalDateTime.now()).build()));
        var b = tx.execute(s -> sessions.saveAndFlush(WalkSession.builder().user(user).startedAt(LocalDateTime.now()).build()));
        var now = LocalDateTime.now();
        var start = new CountDownLatch(1);
        try (var pool = Executors.newFixedThreadPool(2)) {
            Callable<Integer> claim = () -> {
                start.await();
                return tx.execute(s -> logs.claimEncounter(a.getId(), b.getId(), now, now.minusMinutes(5)));
            };
            var first = pool.submit(claim);
            var second = pool.submit(claim);
            start.countDown();
            assertThat(first.get(10, TimeUnit.SECONDS) + second.get(10, TimeUnit.SECONDS)).isEqualTo(1);
            Integer afterCooldown = tx.execute(s -> logs.claimEncounter(a.getId(), b.getId(), now.plusMinutes(6), now.plusMinutes(1)));
            assertThat(afterCooldown).isEqualTo(1);
        } finally {
            jdbc.update("DELETE FROM walk_ping_logs WHERE session_a_id = ? AND session_b_id = ?", a.getId(), b.getId());
            tx.executeWithoutResult(s -> users.deleteById(user.getId()));
        }
    }
}
