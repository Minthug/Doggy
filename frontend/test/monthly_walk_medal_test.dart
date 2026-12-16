import 'dart:ui' as ui;
import 'package:doggy/features/walk/data/models/monthly_walk_medal.dart';
import 'package:doggy/features/walk/data/models/walk_milestone.dart';
import 'package:doggy/features/walk/domain/providers/monthly_medal_provider.dart';
import 'package:doggy/features/walk/presentation/screens/monthly_medals_screen.dart';
import 'package:doggy/features/walk/presentation/widgets/monthly_medal_card.dart';
import 'package:doggy/features/walk/presentation/widgets/monthly_walk_medal.dart';
import 'package:doggy/features/walk/presentation/widgets/pixelfx_season_effect.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final medal = MonthlyWalkMedal(
  id: 1,
  year: 2026,
  month: 12,
  dogName: '보리',
  targetMeters: 46500,
  distanceMeters: 47000,
  earnedAt: DateTime(2026, 12, 14),
);

MonthlyMedalProgress progress({bool earned = true, bool hasDog = true}) =>
    MonthlyMedalProgress(
      year: 2026,
      month: 12,
      dogName: hasDog ? '보리' : null,
      targetMeters: hasDog ? 46500 : 0,
      distanceMeters: earned ? 47000 : 20000,
      medal: earned ? medal : null,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('시작 메달은 기록이 있어도 지급 날짜가 없으면 미획득으로 처리한다', () {
    final pending = WalkMilestone.fromJson({
      'code': 'DISTANCE_10KM',
      'current': 9999,
      'earnedAt': null,
    });
    expect(pending.earned, isFalse);
    expect(pending.progress, lessThan(1));
    expect(pending.progressText, '9.9 / 10km');
    final first = WalkMilestone.fromJson({
      'code': 'FIRST_WALK',
      'current': 3,
      'earnedAt': '2026-12-09T10:00:00',
    });
    expect(first.earned, isTrue);
    expect(first.progressText, '1 / 1회');
    expect(
      () => WalkMilestone.fromJson({'code': 'UNKNOWN', 'current': 0}),
      throwsFormatException,
    );
  });

  testWidgets('픽셀 메달은 투명한 모서리와 선명한 도트 경계를 유지한다', (tester) async {
    for (final month in [3, 6, 9, 12]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: RepaintBoundary(
                key: const ValueKey('pixel-medal-art'),
                child: WalkMedalArt(year: 2026, month: month, size: 64),
              ),
            ),
          ),
        ),
      );
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('pixel-medal-art')),
      );
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1);
        final rgba = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        expect(image.width, 64);
        expect(image.height, 64);
        expect(rgba.getUint8(3), 0);
        expect(rgba.getUint8((32 * 64 + 32) * 4 + 3), 255);
        for (var i = 3; i < rgba.lengthInBytes; i += 4) {
          expect(rgba.getUint8(i), anyOf(0, 255));
        }
        image.dispose();
      });
      expect(tester.takeException(), isNull);
    }
  });

  test('네 계절 PixelFX 시트가 실제로 디코딩되고 프레임 크기가 일치한다', () async {
    for (final month in [3, 6, 9, 12]) {
      final bytes = await rootBundle.load(pixelFxSeasonAsset(month));
      final codec = await ui.instantiateImageCodec(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
      );
      final frame = await codec.getNextFrame();
      expect(frame.image.width, 784);
      expect(frame.image.height, 784);
      frame.image.dispose();
      codec.dispose();
    }
  });

  testWidgets('네 계절 효과는 상호작용할 때만 재생되고 자동으로 끝난다', (tester) async {
    final effect = find.byKey(const ValueKey('monthly-medal-season-effect'));
    for (final month in [3, 6, 9, 12]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: WalkMedalArt(
                key: ValueKey(month),
                year: 2026,
                month: month,
                interactive: true,
              ),
            ),
          ),
        ),
      );
      expect(effect, findsNothing);
      await tester.tap(find.byType(WalkMedalArt));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(effect, findsOneWidget);
      expect(tester.takeException(), isNull);
      // 재터치 시 효과가 겹쳐 쌓이지 않고 한 번 더 재생된다.
      await tester.tap(find.byType(WalkMedalArt));
      await tester.pumpAndSettle();
      expect(effect, findsNothing);
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('터치하면 회전하고 드래그를 놓으면 정면으로 돌아온다', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: WalkMedalArt(year: 2026, month: 12, interactive: true),
          ),
        ),
      ),
    );
    final rotation = find.byKey(const ValueKey('monthly-medal-rotation'));
    double facing() => tester.widget<Transform>(rotation).transform.entry(0, 0);
    expect(facing(), closeTo(1, 0.0001));
    await tester.tap(find.byType(WalkMedalArt));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));
    expect(facing(), lessThan(0.9));
    await tester.pumpAndSettle();
    expect(facing(), closeTo(1, 0.0001));
    final gesture = await tester.startGesture(tester.getCenter(rotation));
    await gesture.moveBy(const Offset(30, 0));
    await gesture.moveBy(const Offset(45, 0));
    await tester.pump();
    expect(facing(), lessThan(0.9));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(facing(), closeTo(1, 0.0001));
    expect(tester.takeException(), isNull);
  });

  testWidgets('동작 줄이기 설정에서는 자동 회전하지 않는다', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: Scaffold(
            body: Center(
              child: WalkMedalArt(year: 2026, month: 12, interactive: true),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(WalkMedalArt));
    await tester.pump(const Duration(milliseconds: 180));
    final transform = tester.widget<Transform>(
      find.byKey(const ValueKey('monthly-medal-rotation')),
    );
    expect(transform.transform.entry(0, 0), 1);
    expect(
      find.byKey(const ValueKey('monthly-medal-season-effect')),
      findsNothing,
    );
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  test('서버 메달과 지급 시점의 이름·목표를 파싱한다', () {
    final parsed = MonthlyMedalProgress.fromJson({
      'year': 2026,
      'month': 12,
      'dogName': '보리',
      'targetMeters': 46500,
      'distanceMeters': 47000,
      'medal': {
        'id': 1,
        'year': 2026,
        'month': 12,
        'dogName': '보리',
        'targetMeters': 46500,
        'distanceMeters': 47000,
        'earnedAt': '2026-12-14T12:00:00',
      },
    });
    expect(parsed.progress, 1);
    expect(parsed.medal!.dogName, '보리');
    expect(parsed.medal!.earnedAt, DateTime(2026, 12, 14, 12));
    expect(progress(earned: false, hasDog: false).progress, 0);
    expect(progress(earned: false).progress, closeTo(0.43, 0.01));
  });

  Future<void> pump(
    WidgetTester tester,
    MonthlyMedalProgress value, {
    bool collection = false,
    List<WalkMilestone> milestones = const [],
  }) async {
    await tester.binding.setSurfaceSize(const Size(320, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          monthlyMedalProgressProvider.overrideWith((ref) async => value),
          walkMilestonesProvider.overrideWith((ref) async => milestones),
          monthlyMedalsProvider.overrideWith(
            (ref) async => value.medal == null ? [] : [value.medal!],
          ),
        ],
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: collection
              ? const MonthlyMedalsScreen()
              : const Scaffold(
                  body: SingleChildScrollView(child: MonthlyMedalCard()),
                ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('메달을 누르면 축하 화면과 실제 메달함으로 이동한다', (tester) async {
    await pump(tester, progress());
    await tester.tap(find.text('이번 달 메달 보기'));
    await tester.pumpAndSettle();
    expect(find.text('함께 해냈어요!'), findsOneWidget);
    expect(find.text('2026.12.14 획득'), findsOneWidget);
    await tester.tap(find.text('메달함 보기'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('모은 메달 1개'), 250);
    expect(find.text('모은 메달 1개'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('미달성은 메달 보기 없이 실제 거리와 진행률을 보여준다', (tester) async {
    await pump(tester, progress(earned: false));
    expect(find.text('이번 달 메달 보기'), findsNothing);
    expect(find.text('20.0 / 46.5km · 43%'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('반려견이 없으면 자동 지급하지 않고 등록 안내를 보여준다', (tester) async {
    await pump(
      tester,
      progress(earned: false, hasDog: false),
      collection: true,
    );
    expect(find.text('반려견을 등록하고 첫 메달을 준비해보세요.'), findsOneWidget);
    expect(find.textContaining('첫 메달을 기다리고'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('첫 산책 획득과 10회·10km 진행 상태를 작은 화면에서 확인한다', (tester) async {
    await pump(
      tester,
      progress(earned: false),
      collection: true,
      milestones: [
        WalkMilestone(
          kind: WalkMilestoneKind.firstWalk,
          current: 3,
          earnedAt: DateTime(2026, 12, 9),
        ),
        const WalkMilestone(kind: WalkMilestoneKind.walks10, current: 3),
        const WalkMilestone(
          kind: WalkMilestoneKind.distance10km,
          current: 9022,
        ),
      ],
    );
    expect(find.text('시작 메달'), findsOneWidget);
    expect(find.text('획득'), findsOneWidget);
    await tester.ensureVisible(find.text('첫 산책'));
    await tester.tap(find.text('첫 산책'));
    await tester.pumpAndSettle();
    expect(find.text('새로운 시작을 축하해요!'), findsOneWidget);
    expect(find.text('2026.12.09 획득'), findsOneWidget);
    await tester.tap(find.text('닫기'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('산책 10회'));
    await tester.tap(find.text('산책 10회'));
    await tester.pumpAndSettle();
    expect(find.text('다음 메달을 향해'), findsOneWidget);
    expect(find.text('산책을 10회 완료하면 받을 수 있어요.'), findsOneWidget);
    expect(find.text('3 / 10회'), findsWidgets);
    expect(
      find.byKey(const ValueKey('monthly-medal-season-effect')),
      findsNothing,
    );
    await tester.tap(find.text('닫기'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('누적 10km'));
    expect(find.text('9.0 / 10km'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
