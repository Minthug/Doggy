import 'package:dio/dio.dart';
import 'package:doggy/features/auth/data/models/legal_documents.dart';
import 'package:doggy/features/auth/data/repositories/auth_repository.dart';
import 'package:doggy/features/auth/domain/providers/legal_provider.dart';
import 'package:doggy/features/auth/presentation/screens/terms_acceptance_screen.dart';
import 'package:doggy/features/auth/presentation/widgets/legal_consent_section.dart';
import 'package:doggy/features/home/data/models/user_profile_model.dart';
import 'package:doggy/features/home/domain/providers/home_provider.dart';
import 'package:doggy/features/home/presentation/screens/main_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _documents = LegalDocuments(
  version: 'test-version',
  draft: true,
  documents: [
    LegalDocument(
      key: 'TERMS',
      title: '이용약관',
      required: true,
      content: '이용약관 전체 본문',
    ),
    LegalDocument(
      key: 'PRIVACY',
      title: '개인정보 수집·이용 동의',
      required: true,
      content: '개인정보 전체 본문',
    ),
    LegalDocument(
      key: 'ADDITIONAL_INFO',
      title: '선택 개인정보 수집·이용 동의',
      required: false,
      content: '선택 정보 전체 본문',
    ),
  ],
);

void main() {
  testWidgets('본문을 다시 열면 최신 파기 정책을 표시하고 가입 입력은 유지한다', (tester) async {
    var fetches = 0;
    LegalConsent? consent;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          legalDocumentsProvider.overrideWith((ref) async {
            fetches++;
            return LegalDocuments(
              version: 'v$fetches',
              draft: true,
              documents: [
                _documents.documents.first,
                LegalDocument(
                  key: 'PRIVACY',
                  title: '개인정보 수집·이용 동의',
                  required: true,
                  content: fetches == 1 ? '이전 본문' : '새 파기 정책',
                ),
              ],
            );
          }),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  const TextField(),
                  LegalConsentSection(onChanged: (value) => consent = value),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '작성 중인 닉네임');
    await tester.tap(find.byType(Checkbox).at(0));
    await tester.tap(find.byType(Checkbox).at(1));
    await tester.pump();
    expect(consent!.version, 'v1');
    await tester.tap(find.widgetWithText(TextButton, '보기').at(1));
    await tester.pumpAndSettle();
    expect(find.text('새 파기 정책'), findsOneWidget);
    expect(find.text('이전 본문'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('작성 중인 닉네임'), findsOneWidget);
    expect(consent, isNull);
    expect(
      tester
          .widgetList<Checkbox>(find.byType(Checkbox))
          .every((box) => box.value == false),
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('약관 버전이 바뀌면 체크를 해제하고 새 문서를 다시 확인한다', (tester) async {
    final dio = Dio();
    var requests = 0;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          handler.reject(
            DioException(
              requestOptions: request,
              response: Response(requestOptions: request, statusCode: 400),
            ),
          );
        },
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(AuthRepository(dio)),
          legalDocumentsProvider.overrideWith((ref) async {
            requests++;
            return LegalDocuments(
              version: 'version-$requests',
              draft: true,
              documents: _documents.documents,
            );
          }),
        ],
        child: const MaterialApp(home: TermsAcceptanceScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox).at(0));
    await tester.tap(find.byType(Checkbox).at(1));
    await tester.pump();
    await tester.tap(find.text('동의하고 계속하기'));
    await tester.pumpAndSettle();
    expect(requests, 2);
    expect(
      tester
          .widgetList<Checkbox>(find.byType(Checkbox))
          .every((box) => box.value == false),
      isTrue,
    );
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '동의하고 계속하기'))
          .onPressed,
      isNull,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('약관 본문을 읽어도 자동 동의하지 않고 필수 동의를 따로 받는다', (tester) async {
    LegalConsent? consent;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          legalDocumentsProvider.overrideWith((ref) async => _documents),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: LegalConsentSection(
                includeOptional: true,
                onChanged: (value) => consent = value,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widgetList<Checkbox>(find.byType(Checkbox))
          .every((box) => box.value == false),
      isTrue,
    );
    await tester.tap(find.widgetWithText(TextButton, '보기').first);
    await tester.pumpAndSettle();
    expect(find.text('이용약관 전체 본문'), findsOneWidget);
    expect(consent, isNull);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox).at(0));
    await tester.pump();
    expect(consent, isNull);
    await tester.tap(find.byType(Checkbox).at(1));
    await tester.pump();
    expect(consent!.version, 'test-version');
    expect(consent!.additionalInfoAccepted, isFalse);
    await tester.tap(find.byType(Checkbox).at(2));
    await tester.pump();
    expect(consent!.additionalInfoAccepted, isTrue);
    await tester.tap(find.widgetWithText(TextButton, '보기').first);
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(consent!.additionalInfoAccepted, isTrue);
    expect(
      tester
          .widgetList<Checkbox>(find.byType(Checkbox))
          .every((box) => box.value == true),
      isTrue,
    );
    await tester.tap(find.byType(Checkbox).at(0));
    await tester.pump();
    expect(consent, isNull);
    expect(tester.takeException(), isNull);
  });

  test('선택 정보에 동의하지 않으면 전화번호와 생년월일을 가입 요청에서 제외한다', () async {
    final dio = Dio();
    Map<String, dynamic>? sent;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          sent = Map<String, dynamic>.from(request.data);
          handler.resolve(
            Response(
              requestOptions: request,
              data: {'accessToken': 'test', 'refreshToken': 'test'},
            ),
          );
        },
      ),
    );
    final repository = AuthRepository(dio);
    for (final optional in [false, true]) {
      await repository.signUp(
        email: 'dummy@example.com',
        password: 'password123',
        nickname: '더미',
        phone: '01012345678',
        birthDate: '1995-01-01',
        consent: LegalConsent(
          version: 'test-version',
          additionalInfoAccepted: optional,
        ),
      );
      expect(sent!['consent']['version'], 'test-version');
      expect(sent!.containsKey('phone'), optional);
      expect(sent!.containsKey('birthDate'), optional);
    }
  });

  testWidgets('동의 기록이 없는 계정은 주소 등록이나 홈보다 동의 화면을 먼저 본다', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          userProfileProvider.overrideWith(
            (ref) async => UserProfile(id: 1, nickname: '소셜 가입자'),
          ),
          legalConsentStatusProvider.overrideWith((ref) async => false),
          legalDocumentsProvider.overrideWith((ref) async => _documents),
        ],
        child: const MaterialApp(home: MainScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TermsAcceptanceScreen), findsOneWidget);
    expect(find.text('동의하지 않고 로그아웃'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '동의하고 계속하기'))
          .onPressed,
      isNull,
    );
  });

  testWidgets('약관 로딩 실패 때 동의를 막고 다시 불러올 수 있다', (tester) async {
    var fail = true;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          legalDocumentsProvider.overrideWith((ref) async {
            if (fail) throw StateError('offline');
            return _documents;
          }),
        ],
        child: const MaterialApp(home: TermsAcceptanceScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('약관 다시 불러오기'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '동의하고 계속하기'))
          .onPressed,
      isNull,
    );
    fail = false;
    await tester.tap(find.text('약관 다시 불러오기'));
    await tester.pumpAndSettle();
    expect(find.byType(Checkbox), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('동의 저장 실패 시 화면을 유지하고 재시도 성공 후에만 다음으로 간다', (tester) async {
    final dio = Dio();
    var accepted = false;
    var fail = true;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          if (request.method == 'GET') {
            handler.resolve(
              Response(
                requestOptions: request,
                data: {'requiredConsentsAccepted': accepted},
              ),
            );
          } else if (fail) {
            handler.reject(DioException(requestOptions: request));
          } else {
            accepted = true;
            handler.resolve(Response(requestOptions: request, data: {}));
          }
        },
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(AuthRepository(dio)),
          legalDocumentsProvider.overrideWith((ref) async => _documents),
        ],
        child: MaterialApp(
          home: Consumer(
            builder: (context, ref, _) =>
                ref.watch(legalConsentStatusProvider).valueOrNull == true
                ? const Scaffold(body: Text('동의 완료'))
                : const TermsAcceptanceScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox).at(0));
    await tester.tap(find.byType(Checkbox).at(1));
    await tester.pump();
    await tester.tap(find.text('동의하고 계속하기'));
    await tester.pumpAndSettle();
    expect(find.text('동의를 저장하지 못했어요. 다시 시도해주세요.'), findsOneWidget);
    expect(find.text('동의 완료'), findsNothing);
    fail = false;
    await tester.tap(find.text('동의하고 계속하기'));
    await tester.pumpAndSettle();
    expect(find.text('동의 완료'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
