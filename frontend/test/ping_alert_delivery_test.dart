import 'dart:io';
import 'package:dio/dio.dart';
import 'package:doggy/core/notifications/ping_alert.dart';
import 'package:doggy/core/notifications/ping_alert_notifications.dart';
import 'package:doggy/core/notifications/ping_receipt_store.dart';
import 'package:doggy/features/walk/data/repositories/walk_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.now();
  PingAlert alert({String id = 'same-event', int user = 3, DateTime? expiry}) =>
      PingAlert(
        encounterId: id,
        recipientUserId: user,
        sessionId: 10,
        title: '근처 강아지',
        body: '50m 안에 있어요',
        expiresAt: expiry ?? now.add(const Duration(minutes: 5)),
      );

  for (final order in ['응답 먼저', '푸시 먼저', '동시 도착']) {
    test('$order: 두 경로는 같은 알림을 한 번만 울린다', () async {
      final dir = await Directory.systemTemp.createTemp('doggy-ping-');
      final file = File('${dir.path}/receipts.sqlite');
      final firstStore = PingReceiptStore(
        PingReceiptDatabase(NativeDatabase(file)),
      );
      final secondStore = PingReceiptStore(
        PingReceiptDatabase(NativeDatabase(file)),
      );
      var sounds = 0;
      PingAlertPresenter presenter(PingReceiptStore store) =>
          PingAlertPresenter(
            receipts: store,
            currentUserKey: () async => '3_ping',
            notify: (_) async {
              sounds++;
            },
          );
      try {
        if (order == '동시 도착') {
          await Future.wait([
            presenter(firstStore).show(alert()),
            presenter(secondStore).show(alert()),
          ]);
        } else {
          await presenter(firstStore).show(alert());
          await presenter(secondStore).show(alert());
        }
        expect(sounds, 1);
        await firstStore.db.close();
        final restarted = PingReceiptStore(
          PingReceiptDatabase(NativeDatabase(file)),
        );
        try {
          expect(await presenter(restarted).show(alert()), isFalse);
          expect(sounds, 1);
          expect(
            await presenter(restarted).show(alert(id: 'next-encounter')),
            isTrue,
          );
        } finally {
          await restarted.db.close();
        }
      } finally {
        await firstStore.db.close();
        await secondStore.db.close();
        await dir.delete(recursive: true);
      }
    });
  }

  test('만료·다른 계정·로그아웃 상태는 알리지 않고 표시 실패는 다음 응답에서 재시도한다', () async {
    final store = PingReceiptStore(
      PingReceiptDatabase(NativeDatabase.memory()),
    );
    addTearDown(store.db.close);
    String? user = '3_ping';
    var calls = 0;
    var fail = true;
    final presenter = PingAlertPresenter(
      receipts: store,
      currentUserKey: () async => user,
      notify: (_) async {
        calls++;
        if (fail) throw StateError('notification unavailable');
      },
    );
    expect(
      await presenter.show(
        alert(expiry: now.subtract(const Duration(seconds: 1))),
      ),
      isFalse,
    );
    expect(await presenter.show(alert(user: 4)), isFalse);
    user = null;
    expect(await presenter.show(alert()), isFalse);
    expect(calls, 0);
    user = '3_ping';
    await expectLater(presenter.show(alert()), throwsStateError);
    fail = false;
    expect(await presenter.show(alert()), isTrue);
    expect(calls, 2);
  });

  test('위치 응답 알림을 읽고 이전 서버의 204 응답도 허용한다', () async {
    var legacy = false;
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            expect(
              (request.data as Map)['alertDeliveryVersion'],
              Platform.isAndroid ? 2 : 0,
            );
            handler.resolve(
              Response(
                requestOptions: request,
                statusCode: legacy ? 204 : 200,
                data: legacy
                    ? null
                    : {
                        'alerts': [
                          {
                            'encounterId': 'event',
                            'recipientUserId': 3,
                            'sessionId': 10,
                            'title': '근처 강아지',
                            'body': '50m',
                            'expiresAt': now
                                .add(const Duration(seconds: 30))
                                .toUtc()
                                .toIso8601String(),
                          },
                        ],
                      },
              ),
            );
          },
        ),
      );
    final repository = WalkRepository(dio);
    expect(
      (await repository.updateLocation(10, 37, 127)).single.encounterId,
      'event',
    );
    legacy = true;
    expect(await repository.updateLocation(10, 37, 127), isEmpty);
  });
}
