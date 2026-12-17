package com.doggy.backend.global.fcm;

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
@Import(QueryDslConfig.class)
@EnabledIfEnvironmentVariable(named = "DOGGY_AUTH_TEST_DB_URL", matches = "jdbc:postgresql://(localhost|127\\.0\\.0\\.1):[0-9]+/doggy_auth_tx_test")
class PingTimingDatabaseTest {
    @DynamicPropertySource static void database(DynamicPropertyRegistry p) {
        p.add("spring.datasource.url", () -> System.getenv("DOGGY_AUTH_TEST_DB_URL"));
        p.add("spring.datasource.username", () -> "doggy");
        p.add("spring.datasource.password", () -> "doggy");
    }
    @Autowired UserRepository users;
    @Autowired WalkSessionRepository sessions;
    @Autowired JdbcTemplate jdbc;

    @Test void acceptanceIsNotReceiptAndOnlyRecipientCanAcknowledgeIdempotently() {
        var user = users.saveAndFlush(User.builder().nickname("timing-owner").build());
        var other = users.saveAndFlush(User.builder().nickname("timing-other").build());
        var walk = sessions.saveAndFlush(WalkSession.builder().user(user).startedAt(LocalDateTime.now()).build());
        var timing = new PingTimingService(jdbc);
        var now = java.time.Instant.now();
        String id = java.util.UUID.randomUUID().toString();
        var alert = new com.doggy.backend.domain.walk.dto.WalkPingAlert(id,user.getId(),walk.getId(),"title","body",now.plusSeconds(30));
        timing.detected(alert);
        timing.detected(alert);
        timing.started(id);
        timing.finished(id,"accepted");
        assertThat(jdbc.queryForObject("SELECT count(*) FROM walk_ping_receipts WHERE encounter_id=?",Integer.class,id)).isZero();
        var receipt = new PingTimingService.Receipt("background-push","posted",now,now.plusMillis(10),10L);
        assertThatThrownBy(() -> timing.acknowledge(other.getId(),id,receipt))
            .isInstanceOf(com.doggy.backend.global.exception.BusinessException.class);
        timing.acknowledge(user.getId(),id,receipt);
        timing.acknowledge(user.getId(),id,new PingTimingService.Receipt("background-push","posted",now,now.plusSeconds(1),1000L));
        assertThat(jdbc.queryForObject("SELECT processing_ms FROM walk_ping_receipts WHERE encounter_id=?",Long.class,id)).isEqualTo(10L);
        timing.acknowledge(user.getId(),id,new PingTimingService.Receipt("location-response","duplicate",now,now,2L));
        assertThat(jdbc.queryForObject("SELECT count(*) FROM walk_ping_receipts WHERE encounter_id=?",Integer.class,id)).isEqualTo(2);
        assertThatThrownBy(() -> timing.acknowledge(user.getId(),java.util.UUID.randomUUID().toString(),receipt))
            .isInstanceOf(com.doggy.backend.global.exception.BusinessException.class);
        jdbc.update("DELETE FROM users WHERE id=?",user.getId());
        assertThat(jdbc.queryForObject("SELECT count(*) FROM walk_ping_deliveries WHERE encounter_id=?",Integer.class,id)).isZero();
    }

    @Test void arbitrarySourcesAndOutOfRangeDurationsAreRejectedByRequestValidation() {
        try(var factory = jakarta.validation.Validation.buildDefaultValidatorFactory()) {
            var now = java.time.Instant.now();
            assertThat(factory.getValidator().validate(new PingTimingService.Receipt("forged","displayed",now,now,-1L))).hasSize(3);
            assertThat(factory.getValidator().validate(new PingTimingService.Receipt("foreground-push","blocked",now,now,5L))).isEmpty();
        }
    }
}
