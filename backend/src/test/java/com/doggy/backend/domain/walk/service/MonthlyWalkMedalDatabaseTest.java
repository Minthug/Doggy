package com.doggy.backend.domain.walk.service;

import com.doggy.backend.domain.dog.entity.Dog;
import com.doggy.backend.domain.dog.repository.DogRepository;
import com.doggy.backend.domain.household.service.HouseholdService;
import com.doggy.backend.domain.user.entity.User;
import com.doggy.backend.domain.user.repository.UserRepository;
import com.doggy.backend.domain.walk.entity.WalkSession;
import com.doggy.backend.domain.walk.repository.WalkSessionRepository;
import com.doggy.backend.global.config.QueryDslConfig;
import com.doggy.backend.global.fcm.FcmService;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.condition.EnabledIfEnvironmentVariable;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.jdbc.AutoConfigureTestDatabase;
import org.springframework.boot.test.autoconfigure.orm.jpa.DataJpaTest;
import org.springframework.context.annotation.Import;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.context.bean.override.mockito.MockitoBean;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.YearMonth;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

@DataJpaTest(properties = "spring.jpa.hibernate.ddl-auto=validate")
@AutoConfigureTestDatabase(replace = AutoConfigureTestDatabase.Replace.NONE)
@Import({MonthlyWalkMedalService.class, WalkMilestoneService.class, QueryDslConfig.class})
@EnabledIfEnvironmentVariable(named = "DOGGY_AUTH_TEST_DB_URL",
        matches = "jdbc:postgresql://(localhost|127\\.0\\.0\\.1):[0-9]+/doggy_auth_tx_test")
class MonthlyWalkMedalDatabaseTest {
    @Autowired MonthlyWalkMedalService service;
    @Autowired WalkMilestoneService milestones;
    @Autowired UserRepository users;
    @Autowired DogRepository dogs;
    @Autowired WalkSessionRepository walks;
    @Autowired JdbcTemplate jdbc;
    @MockitoBean HouseholdService households;
    @MockitoBean FcmService fcm;

    @DynamicPropertySource static void database(DynamicPropertyRegistry properties) {
        properties.add("spring.datasource.url", () -> System.getenv("DOGGY_AUTH_TEST_DB_URL"));
        properties.add("spring.datasource.username", () -> "doggy");
        properties.add("spring.datasource.password", () -> "doggy");
    }

    private User user() {
        return users.saveAndFlush(User.builder().nickname("medal-test").phone("01012345678")
                .address("테스트 주소").birthDate(LocalDate.of(1995, 1, 1)).build());
    }

    private void completed(User user, int day, int meters, int seconds) {
        var start = LocalDateTime.of(2026, 12, day, 10, 0);
        var walk = WalkSession.builder().user(user).startedAt(start).build();
        walk.complete(start.plusSeconds(seconds), meters, seconds);
        walks.saveAndFlush(walk);
    }

    @Test void milestonesUsePersonalLifetimeRecordsAndAwardExactlyOnceAtEachThreshold() {
        var owner = user();
        var other = user();
        assertThat(milestones.check(owner.getId())).allMatch(m -> m.earnedAt() == null && m.current() == 0);
        completed(owner, 1, 0, 100);
        completed(owner, 1, 10000, 0);
        completed(other, 1, 50000, 100);
        walks.saveAndFlush(WalkSession.builder().user(owner).startedAt(LocalDateTime.now()).build());
        assertThat(milestones.check(owner.getId())).allMatch(m -> m.earnedAt() == null && m.current() == 0);
        completed(owner, 2, 1999, 600);
        var first = milestones.check(owner.getId()).getFirst();
        assertThat(first.code()).isEqualTo("FIRST_WALK");
        assertThat(first.earnedAt()).isEqualTo(LocalDateTime.of(2026, 12, 2, 10, 10));
        for (int day = 3; day <= 10; day++) completed(owner, day, 1000, 600);
        var before = milestones.check(owner.getId());
        assertThat(before.get(1).current()).isEqualTo(9);
        assertThat(before.get(1).earnedAt()).isNull();
        assertThat(before.get(2).current()).isEqualTo(9999);
        assertThat(before.get(2).earnedAt()).isNull();
        completed(owner, 11, 1, 1);
        var after = milestones.check(owner.getId());
        assertThat(after).allMatch(m -> m.earnedAt() != null);
        assertThat(after.getFirst().earnedAt()).isEqualTo(first.earnedAt());
        assertThat(after.get(1).earnedAt()).isEqualTo(LocalDateTime.of(2026, 12, 11, 10, 0, 1));
        assertThat(after.get(2).earnedAt()).isEqualTo(after.get(1).earnedAt());
        assertThat(milestones.check(owner.getId())).isEqualTo(after);
        assertThat(jdbc.queryForObject("SELECT count(*) FROM walk_milestone_medals WHERE user_id = ?", Long.class, owner.getId())).isEqualTo(3);
        assertThat(milestones.check(other.getId()).get(1).earnedAt()).isNull();
        jdbc.update("DELETE FROM users WHERE id = ?", owner.getId());
        assertThat(jdbc.queryForObject("SELECT count(*) FROM walk_milestone_medals WHERE user_id = ?", Long.class, owner.getId())).isZero();
    }

    @Test void persistsOnceAtGoalIsolatesAccountsAndCascadesOnAccountDeletion() {
        var owner = user();
        var other = user();
        var dog = dogs.saveAndFlush(Dog.builder().user(owner).name("보리").breed("말티푸")
                .weightKg(BigDecimal.valueOf(5)).build());
        var month = YearMonth.of(2026, 12);
        var walk = WalkSession.builder().user(owner).startedAt(LocalDateTime.of(2026, 12, 14, 12, 0)).build();
        walk.setDogs(List.of(dog));
        walk.complete(LocalDateTime.of(2026, 12, 14, 18, 0), 46499, 21600);
        walks.saveAndFlush(walk);
        assertThat(service.award(owner.getId(), month).medal()).isNull();
        jdbc.update("UPDATE walk_sessions SET distance_meters = 46500 WHERE id = ?", walk.getId());
        var first = service.award(owner.getId(), month).medal();
        assertThat(first).isNotNull();
        assertThat(first.targetMeters()).isEqualTo(46500);
        assertThat(service.award(owner.getId(), month).medal().id()).isEqualTo(first.id());
        assertThat(service.list(owner.getId())).hasSize(1);
        assertThat(service.list(other.getId())).isEmpty();
        assertThat(service.award(owner.getId(), month.plusMonths(1)).medal()).isNull();
        jdbc.update("DELETE FROM walk_session_dogs WHERE session_id = ?", walk.getId());
        jdbc.update("DELETE FROM users WHERE id = ?", owner.getId());
        assertThat(service.list(owner.getId())).isEmpty();
    }
}
