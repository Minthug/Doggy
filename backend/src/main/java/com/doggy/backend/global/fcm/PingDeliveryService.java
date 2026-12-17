package com.doggy.backend.global.fcm;

import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.core.task.TaskExecutor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;

import java.time.Instant;
import com.doggy.backend.domain.walk.dto.WalkPingAlert;
import java.util.concurrent.RejectedExecutionException;

@Slf4j
@Service
public class PingDeliveryService {
    private final FcmService fcm;
    private final TaskExecutor executor;
    private final PingTimingService timing;

    public PingDeliveryService(FcmService fcm, @Qualifier("pingDeliveryExecutor") TaskExecutor executor, PingTimingService timing) {
        this.fcm = fcm;
        this.executor = executor;
        this.timing = timing;
    }

    private void measure(Runnable action) {
        try { action.run(); } catch (Exception e) { log.warn("만남 전송 측정 저장 실패: {}", e.getClass().getSimpleName()); }
    }

    public void sendAfterCommit(String token, WalkPingAlert alert, boolean dataOnlyAndroid) {
        timing.detected(alert);
        Instant expiresAt = alert.expiresAt();
        Runnable enqueue = () -> {
            try {
                executor.execute(() -> {
                    if (token == null || token.isBlank()) {
                        measure(() -> timing.finished(alert.encounterId(), "no-token"));
                    } else if (Instant.now().isBefore(expiresAt)) {
                        measure(() -> timing.started(alert.encounterId()));
                        boolean accepted = fcm.sendPingToToken(token, alert, dataOnlyAndroid);
                        measure(() -> timing.finished(alert.encounterId(), accepted ? "accepted" : "failed"));
                    } else {
                        measure(() -> timing.finished(alert.encounterId(), "expired"));
                        log.warn("만남 알림 만료: 전송 대기 30초 초과");
                    }
                });
            } catch (RejectedExecutionException e) {
                try { timing.finished(alert.encounterId(), "queue-full"); } catch (Exception ignored) {}
                log.warn("만남 알림 전송 대기열 포화");
            }
        };
        if (TransactionSynchronizationManager.isSynchronizationActive()) {
            TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
                @Override public void afterCommit() { enqueue.run(); }
            });
        } else {
            enqueue.run();
        }
    }
}
