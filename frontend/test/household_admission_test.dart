import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:doggy/core/api/api_client.dart';
import 'package:doggy/features/home/data/models/user_profile_model.dart';
import 'package:doggy/features/home/domain/providers/home_provider.dart';
import 'package:doggy/features/household/presentation/screens/household_screen.dart';
import 'package:doggy/features/household/data/models/household_model.dart';

void main() {
  const storage = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final payload = base64Url.encode(utf8.encode(jsonEncode({'sub': '1'})));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          storage,
          (call) async =>
              call.method == 'read' ? 'header.$payload.signature' : null,
        );
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(storage, null),
  );

  for (final action in ['approve', 'reject', 'remove', 'refresh']) {
    testWidgets('owner can $action after confirmation', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var pending = action != 'remove' && action != 'refresh';
      var member = action == 'remove';
      var validInvite = true;
      var mutations = 0;
      final dio = Dio();
      Map<String, dynamic> family() => {
        'id': 7,
        'name': '승인 테스트 가족',
        'inviteCode': validInvite ? 'ABCDEFGHIJKLMNOPQRST' : null,
        'inviteCodeExpiresAt': validInvite
            ? DateTime.now()
                  .add(const Duration(minutes: 30))
                  .toUtc()
                  .toIso8601String()
            : null,
        'members': [
          {'userId': 1, 'nickname': '관리 보호자', 'role': 'OWNER'},
          if (member) {'userId': 2, 'nickname': '신청 보호자', 'role': 'MEMBER'},
        ],
        'joinRequests': [
          if (pending) {'id': 9, 'userId': 2, 'nickname': '신청 보호자'},
        ],
      };
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.method != 'GET') {
              mutations++;
              if (action == 'remove') {
                member = false;
                validInvite = false;
              } else {
                pending = false;
                member = action == 'approve';
              }
            }
            handler.resolve(
              Response(
                requestOptions: options,
                data: options.path == '/api/dogs' ? [] : family(),
              ),
            );
          },
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dioProvider.overrideWithValue(dio),
            userProfileProvider.overrideWith(
              (ref) async => UserProfile(id: 1, nickname: '관리 보호자'),
            ),
          ],
          child: const MaterialApp(home: HouseholdScreen()),
        ),
      );
      await tester.pumpAndSettle();
      if (action == 'refresh') {
        expect(find.text('가입 승인 대기'), findsNothing);
        pending = true;
        await tester.tap(find.byTooltip('가족 정보 새로고침'));
        await tester.pumpAndSettle();
        expect(find.text('가입 승인 대기'), findsOneWidget);
        expect(mutations, 0);
        return;
      }
      final control = action == 'remove'
          ? find.byTooltip('신청 보호자 내보내기')
          : find.text(action == 'approve' ? '승인' : '거절');
      await tester.ensureVisible(control);
      await tester.tap(control);
      await tester.pumpAndSettle();
      await tester.tap(find.text('취소').last);
      await tester.pumpAndSettle();
      expect(mutations, 0);
      await tester.tap(control);
      await tester.pumpAndSettle();
      await tester.tap(
        find
            .text(
              action == 'remove'
                  ? '내보내기'
                  : action == 'approve'
                  ? '승인하기'
                  : '거절하기',
            )
            .last,
      );
      await tester.pumpAndSettle();
      expect(mutations, 1);
      expect(find.text('가입 승인 대기'), findsNothing);
      expect(
        find.text('신청 보호자'),
        action == 'approve' ? findsOneWidget : findsNothing,
      );
      if (action == 'remove') {
        expect(find.text('사용 가능한 코드가 없어요'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('applicant can cancel without getting family membership', (
    tester,
  ) async {
    var pending = true;
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (options.path == '/api/households/me') {
            handler.reject(
              DioException(
                requestOptions: options,
                response: Response(requestOptions: options, statusCode: 404),
              ),
            );
          } else if (options.path == '/api/households/join-request') {
            if (options.method == 'DELETE') pending = false;
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: pending ? 200 : 204,
                data: pending
                    ? {
                        'id': 9,
                        'householdName': '신청한 가족',
                        'expiresAt': DateTime.now()
                            .add(const Duration(hours: 24))
                            .toIso8601String(),
                      }
                    : null,
              ),
            );
          } else {
            handler.resolve(Response(requestOptions: options, data: []));
          }
        },
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [dioProvider.overrideWithValue(dio)],
        child: const MaterialApp(home: HouseholdScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('가족 가입 승인 대기 중'), findsOneWidget);
    expect(find.text('코드 재발급'), findsNothing);
    await tester.tap(find.text('신청 취소'));
    await tester.pumpAndSettle();
    expect(pending, isFalse);
    expect(find.text('아직 가구가 없어요'), findsOneWidget);
  });

  test('expired and legacy invitations are not shown as usable', () {
    Household family(String? expiry) => Household.fromJson({
      'id': 7,
      'name': '가족',
      'inviteCode': 'ABCDEFGHIJKLMNOPQRST',
      'members': [],
      'inviteCodeExpiresAt': expiry,
    });
    expect(family(null).hasValidInviteCode, isFalse);
    expect(
      family(
        DateTime.now()
            .subtract(const Duration(minutes: 1))
            .toUtc()
            .toIso8601String(),
      ).hasValidInviteCode,
      isFalse,
    );
    expect(
      family(
        DateTime.now()
            .add(const Duration(minutes: 30))
            .toUtc()
            .toIso8601String(),
      ).hasValidInviteCode,
      isTrue,
    );
  });
}
