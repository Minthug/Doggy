package com.doggy.backend.global.fcm;

import com.google.firebase.FirebaseApp;
import com.google.firebase.messaging.AndroidConfig;
import com.google.firebase.messaging.AndroidNotification;
import com.google.firebase.messaging.ApnsConfig;
import com.google.firebase.messaging.Aps;
import com.google.firebase.messaging.FirebaseMessaging;
import com.google.firebase.messaging.Message;
import com.google.firebase.messaging.Notification;
import lombok.extern.slf4j.Slf4j;
import org.springframework.stereotype.Service;
import com.doggy.backend.domain.walk.dto.WalkPingAlert;
import com.google.firebase.messaging.ApsAlert;
import java.util.Map;

@Slf4j
@Service
public class FcmService {

    public void sendToToken(String fcmToken, String title, String body) {
        sendToToken(fcmToken, title, body, Channel.WALK_REMINDER);
    }

    public void sendToToken(String fcmToken, String title, String body, Channel channel) {
        send(fcmToken, title, body, channel, Map.of(), false);
    }

    public boolean sendPingToToken(String token, WalkPingAlert alert, boolean dataOnlyAndroid) {
        return send(token, alert.title(), alert.body(), Channel.PING, Map.of(
                "channel", "ping", "encounterId", alert.encounterId(), "recipientUserId", alert.recipientUserId().toString(),
                "sessionId", alert.sessionId().toString(), "expiresAt", alert.expiresAt().toString(),
                "title", alert.title(), "body", alert.body()), dataOnlyAndroid);
    }

    private boolean send(String fcmToken, String title, String body, Channel channel,
                      Map<String, String> data, boolean dataOnlyAndroid) {
        if (fcmToken == null || fcmToken.isBlank()) return false;
        if (FirebaseApp.getApps().isEmpty()) {
            log.warn("[FCM] Firebase 미초기화 상태 — 푸시 전송 불가: {}", title);
            return false;
        }

        try {
            var android = AndroidConfig.builder()
                    .setPriority(channel == Channel.PING ? AndroidConfig.Priority.HIGH : AndroidConfig.Priority.NORMAL)
                    .putData("channel", channel.channelId);
            if (!dataOnlyAndroid) {
                android.setNotification(AndroidNotification.builder().setChannelId(channel.channelId).build());
            }
            var apns = ApnsConfig.builder().setAps(Aps.builder().setSound("default")
                    .setAlert(ApsAlert.builder().setTitle(title).setBody(body).build()).build());
            if (channel == Channel.PING) {
                android.setTtl(30_000);
                apns.putHeader("apns-expiration", Long.toString(java.time.Instant.now().plusSeconds(30).getEpochSecond()));
            }
            var builder = Message.builder()
                    .setToken(fcmToken)
                    .putAllData(data)
                    // Android: 채널 지정 + heads-up 우선순위
                    .setAndroidConfig(android.build())
                    // iOS: 즉시 표시 (critical 아닌 일반 알림)
                    .setApnsConfig(apns.build());
            if (!dataOnlyAndroid) {
                builder.setNotification(Notification.builder().setTitle(title).setBody(body).build());
            }
            Message message = builder.build();

            String response = FirebaseMessaging.getInstance().send(message);
            log.info("FCM 접수 [{}] encounterId={} messageId={}", channel.channelId, data.get("encounterId"), response);
            return true;
        } catch (Exception e) {
            log.warn("FCM 전송 실패 [{}] encounterId={} type={}", channel.channelId, data.get("encounterId"), e.getClass().getSimpleName());
            return false;
        }
    }

    public enum Channel {
        PING("ping"),
        WALK_REMINDER("walk_reminder"),
        WEATHER("weather"),
        ACHIEVEMENT("achievement");

        public final String channelId;
        Channel(String channelId) { this.channelId = channelId; }
    }
}
