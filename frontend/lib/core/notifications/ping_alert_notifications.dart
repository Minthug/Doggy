import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/foundation.dart';
import 'dart:async';
import 'ping_timing.dart';
import '../storage/local_cache.dart';
import 'in_app_banner.dart';
import 'ping_alert.dart';
import 'ping_receipt_store.dart';

class PingAlertPresenter {
  final PingReceiptStore receipts;
  final Future<String?> Function() currentUserKey;
  final Future<void> Function(PingAlert alert) notify;
  final DateTime Function() now;

  PingAlertPresenter({
    required this.receipts,
    required this.currentUserKey,
    required this.notify,
    DateTime Function()? now,
  }) : now = now ?? DateTime.now;

  Future<bool> show(PingAlert alert) async {
    if (!now().isBefore(alert.expiresAt) ||
        await currentUserKey() != '${alert.recipientUserId}_ping') {
      return false;
    }
    if (!await receipts.claim(alert.encounterId, alert.expiresAt)) return false;
    try {
      // 저장소 조회 중 로그아웃되거나 만료된 알림도 표시하지 않는다.
      if (!now().isBefore(alert.expiresAt) ||
          await currentUserKey() != '${alert.recipientUserId}_ping') {
        await receipts.release(alert.encounterId);
        return false;
      }
      await notify(alert);
      return true;
    } catch (_) {
      await receipts.release(alert.encounterId);
      rethrow;
    }
  }
}

class PingAlertNotifications {
  static Future<PingReceiptStore>? _receipts;
  static Future<void>? _initialization;
  static Future<void>? _flush;
  static final _plugin = FlutterLocalNotificationsPlugin();

  static Future<void> _initialize() async {
    await _plugin.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(
          const AndroidNotificationChannel(
            'ping',
            '근처 강아지 알림',
            description: '주변 50m 내 산책 중인 강아지 알림',
            importance: Importance.max,
            playSound: true,
            enableVibration: true,
          ),
        );
  }

  static Future<void> show(
    PingAlert alert, {
    bool emitBanner = false,
    String source = 'background-push',
  }) async {
    final receivedAt = DateTime.now();
    final clock = Stopwatch()..start();
    final receipts = await (_receipts ??= PingReceiptStore.open());
    final timing = PingTiming(receipts);
    if (await LocalCache.currentUserKey('ping') !=
        '${alert.recipientUserId}_ping') {
      return;
    }
    Future<void> record(String outcome) async {
      try {
        await timing.record(
          alert,
          source,
          outcome,
          receivedAt,
          clock.elapsedMilliseconds,
        );
      } catch (_) {
        /* Measurement must never prevent a notification. */
      }
    }

    await record('received');
    var outcome = 'failed';
    var blocked = false;
    try {
      await (_initialization ??= _initialize());
      final posted = await PingAlertPresenter(
        receipts: receipts,
        currentUserKey: () => LocalCache.currentUserKey('ping'),
        notify: (alert) async {
          final id =
              int.parse(
                alert.encounterId.replaceAll('-', '').substring(0, 8),
                radix: 16,
              ) &
              0x7fffffff;
          final android = _plugin
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >();
          final channels = await android?.getNotificationChannels();
          final pingChannels = channels?.where(
            (channel) => channel.id == 'ping',
          );
          if (await android?.areNotificationsEnabled() == false ||
              (pingChannels?.isNotEmpty == true &&
                  pingChannels!.first.importance == Importance.none)) {
            blocked = true;
            return;
          }
          await _plugin.show(
            id,
            alert.title,
            alert.body,
            NotificationDetails(
              android: AndroidNotificationDetails(
                'ping',
                '근처 강아지 알림',
                tag: alert.encounterId,
                importance: Importance.max,
                priority: Priority.high,
                playSound: true,
                enableVibration: true,
                onlyAlertOnce: true,
              ),
              iOS: const DarwinNotificationDetails(
                presentAlert: false,
                presentSound: true,
              ),
            ),
          );
          if (kDebugMode) debugPrint('[근접 알림] 표시 경로: $source');
          if (emitBanner) {
            InAppBanner.emit(
              title: alert.title,
              body: alert.body,
              type: BannerType.ping,
            );
          }
        },
      ).show(alert);
      if (blocked) await receipts.release(alert.encounterId);
      outcome = posted
          ? (blocked ? 'blocked' : 'posted')
          : (DateTime.now().isBefore(alert.expiresAt)
                ? 'duplicate'
                : 'expired');
    } finally {
      await record(outcome);
      if (kDebugMode) {
        debugPrint(
          '[근접 알림 측정] id=${alert.encounterId} source=$source outcome=$outcome processingMs=${clock.elapsedMilliseconds}',
        );
      }
      if (source == 'background-push') {
        try {
          await timing.flush();
        } catch (_) {}
      } else {
        unawaited(flushTiming());
      }
    }
  }

  static Future<void> flushTiming() =>
      _flush ??= _flushTiming().whenComplete(() {
        _flush = null;
      });

  static Future<void> _flushTiming() async {
    try {
      final receipts = await (_receipts ??= PingReceiptStore.open());
      await PingTiming(receipts).flush();
    } catch (_) {
      /* Retry on the next location response or initialization. */
    }
  }
}
