import 'package:doggy/features/auth/data/oauth_login_attempt.dart';
import 'package:doggy/features/auth/presentation/screens/login_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

class _Launcher extends UrlLauncherPlatform {
  @override
  LinkDelegate? get linkDelegate => null;

  bool succeeds = true;
  bool throws = false;
  int canLaunchCalls = 0;
  String? url;
  PreferredLaunchMode? mode;

  @override
  Future<bool> canLaunch(String url) async {
    canLaunchCalls++;
    return false;
  }

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    this.url = url;
    mode = options.mode;
    if (throws) throw StateError('browser unavailable');
    return succeeds;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late UrlLauncherPlatform previous;
  late _Launcher launcher;
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    previous = UrlLauncherPlatform.instance;
    launcher = _Launcher();
    UrlLauncherPlatform.instance = launcher;
  });
  tearDown(() => UrlLauncherPlatform.instance = previous);

  for (final entry in {
    '카카오로 로그인': 'kakao',
    '네이버로 로그인': 'naver',
    'Google로 로그인': 'google',
  }.entries) {
    testWidgets(
      '${entry.value} opens the external browser even when capability checks would fail',
      (tester) async {
        await tester.pumpWidget(
          const ProviderScope(child: MaterialApp(home: LoginScreen())),
        );
        final button = find.text(entry.key);
        await tester.scrollUntilVisible(
          button,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(button);
        await tester.pumpAndSettle();
        final uri = Uri.parse(launcher.url!);
        expect(uri.scheme, 'https');
        expect(uri.path, '/oauth2/authorization/${entry.value}');
        expect(launcher.mode, PreferredLaunchMode.externalApplication);
        expect(launcher.canLaunchCalls, 0);
        expect(
          await OAuthLoginAttempt.takeVerifier(
            uri.queryParameters['app_challenge'],
          ),
          isNotNull,
        );
      },
    );
  }

  for (final throws in [false, true]) {
    testWidgets(
      'browser failure clears the attempt and displays an error (throws=$throws)',
      (tester) async {
        launcher.succeeds = false;
        launcher.throws = throws;
        await tester.pumpWidget(
          const ProviderScope(child: MaterialApp(home: LoginScreen())),
        );
        final button = find.text('카카오로 로그인');
        await tester.scrollUntilVisible(
          button,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(
          find.text('로그인 페이지를 열지 못했어요. 브라우저를 확인하고 다시 시도해주세요.'),
          findsOneWidget,
        );
        expect(
          await OAuthLoginAttempt.takeVerifier(
            Uri.parse(launcher.url!).queryParameters['app_challenge'],
          ),
          isNull,
        );
      },
    );
  }
}
