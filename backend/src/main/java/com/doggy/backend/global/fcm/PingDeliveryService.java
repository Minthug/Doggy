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

    public PingDeliveryService(FcmService fcm, @Qualifier("pingDeliveryExecutor") TaskExecutor executor) {
        this.fcm = fcm;
        this.executor = executor;
    }

    public void sendAfterCommit(String token, WalkPingAlert alert, boolean dataOnlyAndroid) {
        if (token == null || token.isBlank()) return;
        Instant expiresAt = alert.expiresAt();
        Runnable enqueue = () -> {
            try {
                executor.execute(() -> {
                    if (Instant.now().isBefore(expiresAt)) {
                        fcm.sendPingToToken(token, alert, dataOnlyAndroid);
                    } else {
                        log.warn("만남 알림 만료: 전송 대기 30초 초과");
                    }
                });
            } catch (RejectedExecutionException e) {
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
