import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart';
import '../api/api_config.dart';
import '../storage/token_storage.dart';
import '../storage/local_cache.dart';
import '../storage/device_id_storage.dart';
import 'ping_alert.dart';
import 'ping_receipt_store.dart';

/// Durable, idempotent observations. Device timestamps do not imply synchronized clocks.
class PingTiming {
  final PingReceiptStore store;
  PingTiming(this.store);

  Future<void> record(
    PingAlert alert,
    String source,
    String outcome,
    DateTime receivedAt,
    int processingMs,
  ) async {
    final payload = jsonEncode({
      'source': source,
      'outcome': outcome,
      'receivedAt': receivedAt.toUtc().toIso8601String(),
      'finishedAt': DateTime.now().toUtc().toIso8601String(),
      'processingMs': processingMs.clamp(0, 300000),
    });
    await store.db.customStatement(
      '''INSERT OR IGNORE INTO ping_timing_outbox
      (event_id,user_id,source,outcome,payload,created_at) VALUES (?,?,?,?,?,?)''',
      [
        alert.encounterId,
        alert.recipientUserId,
        source,
        outcome,
        payload,
        DateTime.now().millisecondsSinceEpoch,
      ],
    );
  }

  Future<void> flush({
    Future<void> Function(String id, Map<String, dynamic> payload)? send,
    int? userId,
  }) async {
    final token = userId == null ? await TokenStorage.getAccessToken() : null;
    final key = LocalCache.userKey('ping', token);
    final owner =
        userId ?? (key == null ? null : int.tryParse(key.split('_').first));
    if (owner == null) return;
    final dio = Dio(
      BaseOptions(
        baseUrl: validatedApiBaseUrl(),
        followRedirects: false,
        connectTimeout: const Duration(seconds: 3),
        receiveTimeout: const Duration(seconds: 3),
        sendTimeout: const Duration(seconds: 3),
      ),
    );
    try {
      await store.db.customStatement(
        'DELETE FROM ping_timing_outbox WHERE created_at < ?',
        [
          DateTime.now()
              .subtract(const Duration(days: 7))
              .millisecondsSinceEpoch,
        ],
      );
      final rows = await store.db
          .customSelect(
            'SELECT * FROM ping_timing_outbox WHERE user_id = ? ORDER BY created_at LIMIT 10',
            variables: [Variable(owner)],
          )
          .get();
      final budget = Stopwatch()..start();
      for (final row in rows) {
        if (budget.elapsedMilliseconds > 6000) break;
        final id = row.read<String>('event_id');
        final payload =
            jsonDecode(row.read<String>('payload')) as Map<String, dynamic>;
        try {
          if (send != null) {
            await send(id, payload);
          } else {
            // Never refresh or clear login from a background telemetry request.
            final currentToken = await TokenStorage.getAccessToken();
            if (LocalCache.userKey('ping', currentToken) != '${owner}_ping') {
              return;
            }
            await dio.post(
              '/api/walks/ping-deliveries/$id/receipts',
              data: payload,
              options: Options(
                headers: {
                  'Authorization': 'Bearer $currentToken',
                  'X-Device-Id': await DeviceIdStorage.getOrCreateDeviceId(),
                },
              ),
            );
          }
          await store.db.customStatement(
            'DELETE FROM ping_timing_outbox WHERE event_id=? AND source=? AND outcome=?',
            [id, row.read<String>('source'), row.read<String>('outcome')],
          );
        } catch (_) {
          return;
        } // Retain for the next location response or push.
      }
    } finally {
      dio.close();
    }
  }
}
