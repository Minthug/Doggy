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
@Import({QueryDslConfig.class, WalkPingService.class, WalkProximityService.class})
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

    @Test void oldDuplicatePoorAndJumpedGpsCannotReplaceTheLatestReliableFix() {
        var user = users.saveAndFlush(User.builder().nickname("quality").build());
        var walk = sessions.saveAndFlush(WalkSession.builder().user(user).startedAt(LocalDateTime.now()).build());
        var t = java.time.Instant.now().minusSeconds(10);
        service.updateLocationAndPing(user.getId(), walk.getId(), 0, -140, 2, 5.0, t);
        service.updateLocationAndPing(user.getId(), walk.getId(), 0.00005, -140, 2, 5.0, t.plusSeconds(5));
        service.updateLocationAndPing(user.getId(), walk.getId(), 1, -140, 2, 5.0, t.plusSeconds(2));
        var location = locations.findByWalkSession_Id(walk.getId()).orElseThrow();
        assertThat(location.getLat()).isEqualTo(0.00005);
        assertThat(location.isProximityEligible()).isTrue();
        var latest = location.getRecordedAt();
        service.updateLocationAndPing(user.getId(), walk.getId(), 1, -140, 2, 5.0, latest);
        assertThat(location.getLat()).isEqualTo(0.00005);
        service.updateLocationAndPing(user.getId(), walk.getId(), 1, -140, 2, 5.0, t.plusSeconds(6));
        assertThat(location.isProximityEligible()).isFalse();
        assertThat(location.getLat()).isEqualTo(0.00005);
        service.updateLocationAndPing(user.getId(), walk.getId(), 0.00005, -140, 2, 70.0, t.plusSeconds(7));
        assertThat(location.isProximityEligible()).isFalse();
        service.updateLocationAndPing(user.getId(), walk.getId(), 0.00005, -140, 2, 5.0, t.plusSeconds(8));
        assertThat(location.isProximityEligible()).isTrue();
        service.updateLocationAndPing(user.getId(), walk.getId(), 0.00005, -140, 2, 5.0, java.time.Instant.now().plusSeconds(60));
        assertThat(location.isProximityEligible()).isFalse();
        service.updateLocationAndPing(user.getId(), walk.getId(), 0.00005, -140, 2, 5.0, t.plusSeconds(9));
        assertThat(location.isProximityEligible()).isTrue();
    }

    @Test void accurateBoundaryFlickerNeedsNewStableGpsAndStateIsRemovedOnCompletion() {
        var owner = users.saveAndFlush(User.builder().nickname("boundary-a").build());
        var other = users.saveAndFlush(User.builder().nickname("boundary-b").build());
        var a = sessions.saveAndFlush(WalkSession.builder().user(owner).startedAt(LocalDateTime.now()).build());
        var b = sessions.saveAndFlush(WalkSession.builder().user(other).startedAt(LocalDateTime.now()).build());
        a.setDogs(java.util.List.of(dogs.saveAndFlush(com.doggy.backend.domain.dog.entity.Dog.builder().user(owner).name("a").build())));
        b.setDogs(java.util.List.of(dogs.saveAndFlush(com.doggy.backend.domain.dog.entity.Dog.builder().user(other).name("b").build())));
        sessions.flush();
        var t = java.time.Instant.now().minusSeconds(14);
        service.updateLocationAndPing(owner.getId(), a.getId(), 0, -140, 2, 5.0, t);
        assertThat(service.updateLocationAndPing(other.getId(), b.getId(), 48 / 111195.0, -140, 2, 5.0, t.plusSeconds(1))).isEmpty();
        jdbc.update("UPDATE walk_proximity_states SET pending_at = now() - interval '4 seconds' WHERE session_a_id = ?", a.getId());
        assertThat(service.updateLocationAndPing(other.getId(), b.getId(), 51 / 111195.0, -140, 2, 5.0, t.plusSeconds(5))).isEmpty();
        assertThat(service.updateLocationAndPing(owner.getId(), a.getId(), 0, -140, 2, 5.0, t.plusSeconds(7))).isEmpty();
        assertThat(service.updateLocationAndPing(other.getId(), b.getId(), 49 / 111195.0, -140, 2, 5.0, t.plusSeconds(10))).isEmpty();
        assertThat(logs.findAllBySessionId(a.getId())).isEmpty();
        jdbc.update("UPDATE walk_proximity_states SET pending_at = now() - interval '4 seconds' WHERE session_a_id = ?", a.getId());
        assertThat(service.updateLocationAndPing(owner.getId(), a.getId(), 0, -140, 2, 5.0, t.plusSeconds(12))).isEmpty();
        assertThat(service.updateLocationAndPing(other.getId(), b.getId(), 49 / 111195.0, -140, 2, 5.0, t.plusSeconds(13))).hasSize(1);
        assertThat(logs.findAllBySessionId(a.getId())).hasSize(1);
        jdbc.update("UPDATE walk_ping_logs SET pinged_at = now() - interval '6 minutes' WHERE session_a_id = ?", a.getId());
        assertThat(service.updateLocationAndPing(owner.getId(), a.getId(), 0, -140, 2, 5.0, t.plusSeconds(14))).isEmpty();
        assertThat(jdbc.queryForObject("SELECT count(*) FROM walk_ping_logs WHERE session_a_id = ? AND pinged_at > now() - interval '1 minute'", Long.class, a.getId())).isZero();
        org.mockito.Mockito.verify(delivery, org.mockito.Mockito.times(2)).sendAfterCommit(org.mockito.ArgumentMatchers.isNull(), org.mockito.ArgumentMatchers.any(), org.mockito.ArgumentMatchers.eq(true));
        service.removeLocation(a.getId());
        assertThat(jdbc.queryForObject("SELECT count(*) FROM walk_proximity_states WHERE session_a_id = ?", Long.class, a.getId())).isZero();
    }

    @Test void peerFixAgeIsCheckedIndependentlyOfTheHttpReceptionTime() {
        var user = users.saveAndFlush(User.builder().nickname("stale-fix").build());
        var walk = sessions.saveAndFlush(WalkSession.builder().user(user).startedAt(LocalDateTime.now()).build());
        var location = WalkLocation.builder().walkSession(walk).lat(0.0).lng(-140.0).build();
        location.acceptFix(0, -140, 5.0, java.time.Instant.now().minusSeconds(31));
        locations.saveAndFlush(location);
        assertThat(locations.findNearby(-1L, 0, -140, 50, LocalDateTime.now().minusSeconds(60))).isEmpty();
        location.acceptFix(0, -140, 5.0, java.time.Instant.now());
        locations.saveAndFlush(location);
        assertThat(locations.findNearby(-1L, 0, -140, 50, LocalDateTime.now().minusSeconds(60))).hasSize(1);
    }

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
    void concurrentQualityUpdatesCreateOneEncounterWithoutDeadlockingThePair() throws Exception {
        var tx = new TransactionTemplate(manager);
        var ids = tx.execute(s -> {
            var u = users.saveAndFlush(User.builder().nickname("gps-race-a").build());
            var v = users.saveAndFlush(User.builder().nickname("gps-race-b").build());
            dogs.saveAndFlush(com.doggy.backend.domain.dog.entity.Dog.builder().user(u).name("a").build());
            dogs.saveAndFlush(com.doggy.backend.domain.dog.entity.Dog.builder().user(v).name("b").build());
            var a = sessions.saveAndFlush(WalkSession.builder().user(u).startedAt(LocalDateTime.now()).build());
            var b = sessions.saveAndFlush(WalkSession.builder().user(v).startedAt(LocalDateTime.now()).build());
            var first = WalkLocation.builder().walkSession(a).lat(0.0).lng(-140.0).build();
            var second = WalkLocation.builder().walkSession(b).lat(0.0001).lng(-140.0).build();
            first.acceptFix(0, -140, 5.0, java.time.Instant.now().minusSeconds(1));
            second.acceptFix(0.0001, -140, 5.0, java.time.Instant.now().minusSeconds(1));
            first.setAlertDeliveryVersion(2); second.setAlertDeliveryVersion(2);
            locations.saveAndFlush(first); locations.saveAndFlush(second);
            return new Long[]{u.getId(), v.getId(), a.getId(), b.getId()};
        });
        var start = new CountDownLatch(1);
        try (var pool = Executors.newFixedThreadPool(2)) {
            var a = pool.submit(() -> { start.await(); return service.updateLocationAndPing(ids[0], ids[2], 0, -140, 2, 5.0, java.time.Instant.now()); });
            var b = pool.submit(() -> { start.await(); return service.updateLocationAndPing(ids[1], ids[3], 0.0001, -140, 2, 5.0, java.time.Instant.now()); });
            start.countDown();
            a.get(10, TimeUnit.SECONDS); b.get(10, TimeUnit.SECONDS);
            assertThat(logs.findAllBySessionId(ids[2])).hasSize(1);
            org.mockito.Mockito.verify(delivery, org.mockito.Mockito.times(2)).sendAfterCommit(org.mockito.ArgumentMatchers.isNull(), org.mockito.ArgumentMatchers.any(), org.mockito.ArgumentMatchers.eq(true));
        } finally {
            jdbc.update("DELETE FROM walk_ping_logs WHERE session_a_id = ? AND session_b_id = ?", ids[2], ids[3]);
            tx.executeWithoutResult(s -> { users.deleteById(ids[0]); users.deleteById(ids[1]); });
        }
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
