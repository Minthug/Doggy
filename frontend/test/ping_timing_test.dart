import 'dart:io';
import 'package:doggy/core/notifications/ping_alert.dart';
import 'package:doggy/core/notifications/ping_receipt_store.dart';
import 'package:doggy/core/notifications/ping_timing.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  PingAlert alert(int user) => PingAlert(
    encounterId: 'event-$user',
    recipientUserId: user,
    sessionId: 1,
    title: '',
    body: '',
    expiresAt: DateTime.now().add(const Duration(seconds: 30)),
  );

  test(
    'offline observations survive restart, isolate users and retry idempotently',
    () async {
      final dir = await Directory.systemTemp.createTemp('ping-timing');
      final path = File('${dir.path}/receipt.sqlite');
      var store = PingReceiptStore(PingReceiptDatabase(NativeDatabase(path)));
      try {
        final received = DateTime.now().toUtc();
        final timing = PingTiming(store);
        await timing.record(
          alert(3),
          'background-push',
          'received',
          received,
          0,
        );
        await timing.record(
          alert(3),
          'background-push',
          'posted',
          received,
          20,
        );
        await timing.record(
          alert(3),
          'background-push',
          'posted',
          received,
          900,
        );
        await timing.record(
          alert(4),
          'foreground-push',
          'blocked',
          received,
          7,
        );
        await timing.flush(
          userId: 3,
          send: (_, _) async {
            throw const SocketException('offline');
          },
        );
        await store.db.close();
        store = PingReceiptStore(PingReceiptDatabase(NativeDatabase(path)));
        final uploaded = <Map<String, dynamic>>[];
        await PingTiming(store).flush(
          userId: 3,
          send: (id, payload) async {
            expect(id, 'event-3');
            uploaded.add(payload);
          },
        );
        expect(
          uploaded.map((p) => p['outcome']),
          containsAll(['received', 'posted']),
        );
        expect(uploaded.length, 2);
        expect(
          uploaded.singleWhere((p) => p['outcome'] == 'posted')['processingMs'],
          20,
        );
        await PingTiming(store).flush(
          userId: 3,
          send: (_, _) async {
            fail('already acknowledged');
          },
        );
        await PingTiming(store).flush(
          userId: 4,
          send: (id, payload) async {
            expect(id, 'event-4');
            expect(payload['outcome'], 'blocked');
          },
        );
        expect(
          await store.db.customSelect('SELECT * FROM ping_timing_outbox').get(),
          isEmpty,
        );
      } finally {
        await store.db.close();
        await dir.delete(recursive: true);
      }
    },
  );

  test(
    'v1 receipt database upgrades without losing duplicate protection',
    () async {
      final dir = await Directory.systemTemp.createTemp('ping-upgrade');
      final path = File('${dir.path}/receipt.sqlite');
      final old = NativeDatabase(path);
      final db = PingReceiptDatabase(old);
      // Construct the actual previous SQLite schema before opening Drift.
      await db.customStatement(
        'CREATE TABLE IF NOT EXISTS ping_receipts(event_id TEXT PRIMARY KEY, expires_at INTEGER NOT NULL)',
      );
      await db.customStatement(
        "INSERT INTO ping_receipts VALUES ('kept', 9999999999999)",
      );
      await db.customStatement('DROP TABLE ping_timing_outbox');
      await db.customStatement('PRAGMA user_version = 1');
      await db.close();
      final store = PingReceiptStore(PingReceiptDatabase(NativeDatabase(path)));
      try {
        expect(
          await store.claim(
            'kept',
            DateTime.now().add(const Duration(minutes: 1)),
          ),
          isFalse,
        );
        await PingTiming(
          store,
        ).record(alert(3), 'location-response', 'failed', DateTime.now(), 1);
        expect(
          await store.db.customSelect('SELECT * FROM ping_timing_outbox').get(),
          hasLength(1),
        );
      } finally {
        await store.db.close();
        await dir.delete(recursive: true);
      }
    },
  );
}
