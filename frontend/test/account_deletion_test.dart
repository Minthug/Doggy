import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:doggy/core/storage/token_storage.dart';
import 'package:doggy/core/notifications/fcm_service.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:doggy/features/auth/data/repositories/auth_repository.dart';
import 'package:doggy/features/auth/domain/providers/auth_provider.dart';
import 'package:doggy/features/profile/presentation/screens/account_deletion_screen.dart';
import 'package:doggy/features/walk/data/local/walk_draft_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Action extends AuthAction {
  _Action(super.ref);
  int calls = 0;
  bool fail = true;
  int statusCode = 400;

  @override
  Future<void> deleteAccount(String password) async {
    calls++;
    if (fail) {
      final request = RequestOptions(path: '/api/users/me');
      throw DioException(
        requestOptions: request,
        response: Response(
          requestOptions: request,
          statusCode: statusCode,
          data: {'message': '비밀번호를 확인해주세요'},
        ),
      );
    }
  }
}

class _Messaging extends Fake implements FirebaseMessaging {}

class _Fcm extends FcmService {
  _Fcm({this.fail = false}) : super(Dio(), messaging: _Messaging());
  final bool fail;
  int revocations = 0;

  @override
  Future<void> revokeLocalToken() async {
    revocations++;
    if (fail) throw StateError('SDK unavailable');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('확인 문구와 최종 확인이 필요하고 실패하면 입력을 유지해 재시도한다', (tester) async {
    late _Action action;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authActionProvider.overrideWith((ref) => action = _Action(ref)),
        ],
        child: const MaterialApp(home: AccountDeletionScreen()),
      ),
    );
    final button = find.widgetWithText(FilledButton, '회원 탈퇴');
    await tester.scrollUntilVisible(
      button,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    await tester.enterText(find.byType(TextField).first, 'wrong-password');
    await tester.enterText(find.byType(TextField).at(1), '탈퇴');
    await tester.pump();
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    // 취소 단계에서는 AuthAction을 읽지 않아 요청 자체가 발생하지 않는다.
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(find.text('탈퇴하기'));
    await tester.pumpAndSettle();
    expect(action.calls, 1);
    expect(find.text('비밀번호를 확인해주세요'), findsOneWidget);
    expect(find.text('wrong-password'), findsOneWidget);
    action.fail = false;
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(find.text('탈퇴하기'));
    await tester.pumpAndSettle();
    expect(action.calls, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('소셜 재인증이 필요하면 계정을 유지하고 로그인 화면으로 안내한다', (tester) async {
    late _Action action;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authActionProvider.overrideWith(
            (ref) => action = _Action(ref)..statusCode = 409,
          ),
        ],
        child: MaterialApp(
          home: const AccountDeletionScreen(),
          routes: {
            '/login': (_) => const Scaffold(body: Text('소셜 로그인 테스트 화면')),
          },
        ),
      ),
    );
    final button = find.widgetWithText(FilledButton, '회원 탈퇴');
    await tester.scrollUntilVisible(
      button,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(find.byType(TextField).at(1), '탈퇴');
    await tester.pump();
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(find.text('탈퇴하기'));
    await tester.pumpAndSettle();
    expect(action.calls, 1);
    final login = find.text('소셜 계정으로 다시 로그인');
    await tester.ensureVisible(login);
    await tester.tap(login);
    await tester.pumpAndSettle();
    expect(find.text('소셜 로그인 테스트 화면'), findsOneWidget);
  });

  for (final scenario in [(false, false), (true, false), (true, true)]) {
    final (success, fcmFailure) = scenario;
    test(
      '서버 탈퇴 ${success ? '성공 시 본인 토큰과 캐시를 삭제한다 (FCM 실패: $fcmFailure)' : '실패 시 로그인·알림 토큰과 산책 임시 기록을 보존한다'}',
      () async {
        final payload = base64Url.encode(
          utf8.encode(jsonEncode({'sub': '71'})),
        );
        final token = 'test.$payload.signature';
        FlutterSecureStorage.setMockInitialValues({
          'access_token': token,
          'refresh_token': 'test-refresh',
        });
        SharedPreferences.setMockInitialValues({
          'cache_71_my_dogs': '[]',
          'cache_71_my_household': '{}',
          'cache_72_my_dogs': '[]',
        });
        final store = WalkDraftStore(
          WalkDraftDatabase(NativeDatabase.memory()),
        );
        addTearDown(store.db.close);
        await store.begin('71_walk_draft', 71, DateTime.now(), '[]');
        await store.begin('72_walk_draft', 72, DateTime.now(), '[]');
        final dio = Dio();
        dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) {
              expect(request.method, 'DELETE');
              expect(request.path, '/api/users/me');
              expect(request.data, {
                'confirmation': '탈퇴',
                'password': 'password123',
              });
              if (success) {
                handler.resolve(
                  Response(requestOptions: request, statusCode: 204),
                );
              } else {
                handler.reject(
                  DioException(
                    requestOptions: request,
                    response: Response(
                      requestOptions: request,
                      statusCode: 400,
                    ),
                  ),
                );
              }
            },
          ),
        );
        final fcm = _Fcm(fail: fcmFailure);
        final container = ProviderContainer(
          overrides: [
            authRepositoryProvider.overrideWithValue(AuthRepository(dio)),
            walkDraftStoreProvider.overrideWith((ref) async => store),
            fcmServiceProvider.overrideWithValue(fcm),
          ],
        );
        addTearDown(container.dispose);
        final call = container
            .read(authActionProvider)
            .deleteAccount('password123');
        if (success) {
          await call;
        } else {
          await expectLater(call, throwsA(isA<DioException>()));
        }
        expect(await TokenStorage.getAccessToken(), success ? isNull : token);
        expect(
          await TokenStorage.getRefreshToken(),
          success ? isNull : 'test-refresh',
        );
        expect(fcm.revocations, success ? 1 : 0);
        expect(await store.load('71_walk_draft'), success ? isNull : isNotNull);
        expect(await store.load('72_walk_draft'), isNotNull);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.containsKey('cache_71_my_dogs'), !success);
        expect(prefs.containsKey('cache_71_my_household'), !success);
        expect(prefs.containsKey('cache_72_my_dogs'), isTrue);
      },
    );
  }
}
