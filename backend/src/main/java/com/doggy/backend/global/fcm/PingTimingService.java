package com.doggy.backend.global.fcm;

import com.doggy.backend.domain.walk.dto.WalkPingAlert;
import com.doggy.backend.global.exception.BusinessException;
import jakarta.validation.constraints.*;
import lombok.RequiredArgsConstructor;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import java.sql.Timestamp;
import java.time.Instant;

@Service
@RequiredArgsConstructor
public class PingTimingService {
    private final JdbcTemplate jdbc;

    @org.springframework.scheduling.annotation.Scheduled(cron = "0 15 4 * * *")
    public void prune() {
        jdbc.update("DELETE FROM walk_ping_deliveries WHERE detected_at < CURRENT_TIMESTAMP - interval '30 days'");
    }

    public void detected(WalkPingAlert alert) {
        jdbc.update("""
            INSERT INTO walk_ping_deliveries(encounter_id,recipient_user_id,session_id,detected_at)
            VALUES (?,?,?,?) ON CONFLICT DO NOTHING
            """, alert.encounterId(), alert.recipientUserId(), alert.sessionId(), Timestamp.from(alert.expiresAt().minusSeconds(30)));
    }

    @org.springframework.transaction.annotation.Transactional(propagation = org.springframework.transaction.annotation.Propagation.REQUIRES_NEW)
    public void started(String id) {
        jdbc.update("UPDATE walk_ping_deliveries SET push_started_at=CURRENT_TIMESTAMP WHERE encounter_id=?", id);
    }

    @org.springframework.transaction.annotation.Transactional(propagation = org.springframework.transaction.annotation.Propagation.REQUIRES_NEW)
    public void finished(String id, String status) {
        jdbc.update("UPDATE walk_ping_deliveries SET push_finished_at=CURRENT_TIMESTAMP,push_status=? WHERE encounter_id=?", status, id);
    }

    public void acknowledge(Long userId, String id, Receipt receipt) {
        // Only the original recipient can acknowledge a server-created event. First observation wins on retries.
        int count = jdbc.update("""
            INSERT INTO walk_ping_receipts(encounter_id,source,outcome,received_at,finished_at,processing_ms)
            SELECT encounter_id,?,?,?,?,? FROM walk_ping_deliveries
            WHERE encounter_id=? AND recipient_user_id=?
            ON CONFLICT (encounter_id,source,outcome) DO UPDATE SET encounter_id=EXCLUDED.encounter_id
            """, receipt.source(), receipt.outcome(), Timestamp.from(receipt.receivedAt()),
                Timestamp.from(receipt.finishedAt()), receipt.processingMs(), id, userId);
        if (count == 0) throw BusinessException.notFound("알림을 찾을 수 없습니다.");
    }

    public record Receipt(
            @NotNull @Pattern(regexp="location-response|foreground-push|background-push") String source,
            @NotNull @Pattern(regexp="posted|blocked|failed|duplicate|expired|received") String outcome,
            @NotNull Instant receivedAt, @NotNull Instant finishedAt,
            @NotNull @Min(0) @Max(300000) Long processingMs) {}
}
