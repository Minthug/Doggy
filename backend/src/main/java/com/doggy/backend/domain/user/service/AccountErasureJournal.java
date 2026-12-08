package com.doggy.backend.domain.user.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.TransactionDefinition;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;
import org.springframework.transaction.support.TransactionTemplate;

import java.time.Instant;
import java.util.Collection;
import java.util.List;
import java.util.UUID;

@Service
@Slf4j
public class AccountErasureJournal {
    private final JdbcTemplate jdbc;
    private final ObjectMapper json;
    private final AccountErasureJournalClient client;
    private final TransactionTemplate transaction;
    private final boolean restoring;

    public AccountErasureJournal(JdbcTemplate jdbc, ObjectMapper json, AccountErasureJournalClient client,
                                PlatformTransactionManager manager, @Value("${doggy.restore.erasure:false}") boolean restoring) {
        this.jdbc = jdbc;
        this.json = json;
        this.client = client;
        this.restoring = restoring;
        transaction = new TransactionTemplate(manager);
        transaction.setPropagationBehavior(TransactionDefinition.PROPAGATION_REQUIRES_NEW);
    }

    public long createdMicros(Long userId) {
        return jdbc.queryForObject("SELECT (extract(epoch FROM created_at) * 1000000)::bigint FROM users WHERE id = ?", Long.class, userId);
    }

    public void prepare(Long userId, Long householdId, Long successorId, Collection<String> images) {
        if (!TransactionSynchronizationManager.isActualTransactionActive()) throw new IllegalStateException("Erasure transaction required");
        var record = new AccountErasureRecord(UUID.randomUUID().toString(), userId, createdMicros(userId), Instant.now().toString(),
                householdId, successorId, successorId == null ? null : createdMicros(successorId), List.copyOf(images));
        // 불확실한 외부 기록은 복원을 막는다. 롤백은 별도 취소 표식으로 남긴다.
        TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
            @Override public void afterCompletion(int status) {
                if (status == STATUS_COMMITTED) confirm(record);
                else if (status == STATUS_ROLLED_BACK) {
                    try { client.send("cancel", record); }
                    catch (RuntimeException e) { log.error("탈퇴 기록 취소 확인 필요: {}", e.getClass().getSimpleName()); }
                } else {
                    log.error("탈퇴 트랜잭션 결과 확인 필요: 복원 차단 상태 유지");
                }
            }
        });
        client.send("prepare", record);
        try {
            jdbc.update("INSERT INTO account_erasure_events(event_id, payload) VALUES (?::uuid, ?)", record.eventId(), json.writeValueAsString(record));
        } catch (java.io.IOException e) {
            throw new IllegalStateException("Erasure serialization failed", e);
        }
    }

    private void confirm(AccountErasureRecord record) {
        try {
            client.send("commit", record);
            transaction.executeWithoutResult(status -> jdbc.update("UPDATE account_erasure_events SET confirmed_at = CURRENT_TIMESTAMP WHERE event_id = ?::uuid", record.eventId()));
        } catch (RuntimeException e) {
            log.error("탈퇴 확정 기록 재전송 대기: {}", e.getClass().getSimpleName());
        }
    }

    @Scheduled(fixedDelay = 60_000)
    public void retryPending() {
        if (restoring) return;
        for (String payload : jdbc.queryForList("SELECT payload FROM account_erasure_events WHERE confirmed_at IS NULL ORDER BY created_at LIMIT 100", String.class)) {
            try { confirm(json.readValue(payload, AccountErasureRecord.class)); }
            catch (java.io.IOException e) { log.error("탈퇴 확정 기록 형식 오류"); }
        }
        jdbc.update("DELETE FROM account_erasure_events WHERE confirmed_at IS NOT NULL AND created_at < CURRENT_TIMESTAMP - INTERVAL '37 days'");
    }
}
