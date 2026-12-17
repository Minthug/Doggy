package com.doggy.backend.global.fcm;

import org.junit.jupiter.api.Test;
import org.springframework.core.task.TaskExecutor;
import org.springframework.transaction.support.TransactionSynchronizationManager;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.RejectedExecutionException;
import static org.mockito.Mockito.*;
import static org.assertj.core.api.Assertions.*;

class PingDeliveryServiceTest {
    private final com.doggy.backend.domain.walk.dto.WalkPingAlert alert = new com.doggy.backend.domain.walk.dto.WalkPingAlert(
            "event", 1L, 1L, "title", "body", java.time.Instant.now().plusSeconds(30));
    @Test void notificationWaitsForCommitAndDoesNotBlockLocationRequest() {
        var fcm = mock(FcmService.class);
        List<Runnable> queued = new ArrayList<>();
        var delivery = new PingDeliveryService(fcm, queued::add, mock(PingTimingService.class));
        TransactionSynchronizationManager.initSynchronization();
        try {
            delivery.sendAfterCommit("test", alert, true);
            assertThat(queued).isEmpty();
            verifyNoInteractions(fcm);
            TransactionSynchronizationManager.getSynchronizations().forEach(s -> s.afterCommit());
            assertThat(queued).hasSize(1);
            verifyNoInteractions(fcm);
            queued.getFirst().run();
            verify(fcm).sendPingToToken("test", alert, true);
        } finally { TransactionSynchronizationManager.clearSynchronization(); }
    }

    @Test void rollbackDoesNotSendNotification() {
        var fcm = mock(FcmService.class);
        TaskExecutor executor = mock(TaskExecutor.class);
        var delivery = new PingDeliveryService(fcm, executor, mock(PingTimingService.class));
        TransactionSynchronizationManager.initSynchronization();
        try {
            delivery.sendAfterCommit("test", alert, true);
            TransactionSynchronizationManager.getSynchronizations().forEach(s -> s.afterCompletion(1));
            verifyNoInteractions(executor, fcm);
        } finally { TransactionSynchronizationManager.clearSynchronization(); }
    }

    @Test void fullQueueDoesNotFailCommittedLocationUpdate() {
        var delivery = new PingDeliveryService(mock(FcmService.class), task -> { throw new RejectedExecutionException(); }, mock(PingTimingService.class));
        assertThatCode(() -> delivery.sendAfterCommit("test", alert, true)).doesNotThrowAnyException();
    }
    @Test void measurementFailureCannotPreventPushAndAcceptanceIsRecordedSeparately() {
        var fcm = mock(FcmService.class);
        var timing = mock(PingTimingService.class);
        doThrow(new RuntimeException("timing database unavailable")).when(timing).started(alert.encounterId());
        when(fcm.sendPingToToken("test",alert,true)).thenReturn(true);
        var service = new PingDeliveryService(fcm, Runnable::run, timing);
        service.sendAfterCommit("test",alert,true);
        verify(timing).detected(alert);
        verify(fcm).sendPingToToken("test",alert,true);
        verify(timing).finished(alert.encounterId(),"accepted");
    }
}
