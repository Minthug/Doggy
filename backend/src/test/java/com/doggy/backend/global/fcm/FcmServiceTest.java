package com.doggy.backend.global.fcm;

import com.doggy.backend.domain.walk.dto.WalkPingAlert;
import com.google.firebase.FirebaseApp;
import com.google.firebase.messaging.*;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.test.util.ReflectionTestUtils;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import static org.mockito.Mockito.*;
import static org.assertj.core.api.Assertions.*;

class FcmServiceTest {
    @Test void newAndroidUsesOnlyDataAndLegacyKeepsSystemNotification() throws Exception {
        var alert = new WalkPingAlert("same-id", 3L, 25L, "title", "body", Instant.now().plusSeconds(30));
        var messaging = mock(FirebaseMessaging.class);
        try (var apps = mockStatic(FirebaseApp.class); var sdk = mockStatic(FirebaseMessaging.class)) {
            apps.when(FirebaseApp::getApps).thenReturn(List.of(mock(FirebaseApp.class)));
            sdk.when(FirebaseMessaging::getInstance).thenReturn(messaging);
            var service = new FcmService();
            service.sendPingToToken("test-device", alert, true);
            service.sendPingToToken("test-device", alert, false);
            var sent = ArgumentCaptor.forClass(Message.class);
            verify(messaging, times(2)).send(sent.capture());
            var dataOnly = sent.getAllValues().getFirst();
            assertThat(ReflectionTestUtils.getField(dataOnly, "notification")).isNull();
            assertThat(ReflectionTestUtils.getField(ReflectionTestUtils.getField(dataOnly, "androidConfig"), "notification")).isNull();
            assertThat(((Map<?, ?>) ReflectionTestUtils.getField(dataOnly, "data")).get("encounterId")).isEqualTo(alert.encounterId());
            var legacy = sent.getAllValues().get(1);
            assertThat(ReflectionTestUtils.getField(legacy, "notification")).isNotNull();
            assertThat(ReflectionTestUtils.getField(ReflectionTestUtils.getField(legacy, "androidConfig"), "notification")).isNotNull();
        }
    }
}
