import 'package:dio/dio.dart';
import 'package:doggy/core/notifications/fcm_service.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

class _Messaging extends Fake implements FirebaseMessaging {
  final calls = <String>[];
  String? failure;

  @override
  Future<void> setAutoInitEnabled(bool enabled) async {
    calls.add('auto:$enabled');
    if (failure == 'auto') throw StateError('auto init unavailable');
  }

  @override
  Future<void> deleteToken() async {
    calls.add('delete');
    if (failure == 'delete') throw StateError('delete unavailable');
  }

  @override
  Future<String?> getToken({String? vapidKey}) async => 'dummy-fcm-token';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  final notificationCalls = <String>[];

  setUp(() {
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    notificationCalls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          notificationCalls.add(call.method);
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  for (final failure in [null, 'auto', 'delete']) {
    test('기기 토큰 폐기와 알림 삭제를 각각 시도한다 (SDK 실패: $failure)', () async {
      final messaging = _Messaging()..failure = failure;
      final dio = Dio();
      var requests = 0;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            requests++;
            handler.reject(DioException(requestOptions: request));
          },
        ),
      );
      final service = FcmService(dio, messaging: messaging);

      final call = service.revokeLocalToken();
      if (failure == null) {
        await call;
      } else {
        await expectLater(call, throwsStateError);
      }

      expect(messaging.calls, ['auto:false', 'delete']);
      expect(notificationCalls, ['cancelAll']);
      // 탈퇴 완료 후에는 서버의 인증 API에 다시 요청하지 않는다.
      expect(requests, 0);
    });
  }

  test('일반 로그아웃도 서버 연결 해제 후 기기 토큰과 알림을 지운다', () async {
    final messaging = _Messaging();
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          expect(request.path, '/api/users/me/fcm-token/unregister');
          expect(request.data, 'dummy-fcm-token');
          handler.resolve(Response(requestOptions: request, statusCode: 204));
        },
      ),
    );

    await FcmService(dio, messaging: messaging).unregisterToken();

    expect(messaging.calls, ['auto:false', 'delete']);
    expect(notificationCalls, ['cancelAll']);
  });
}
