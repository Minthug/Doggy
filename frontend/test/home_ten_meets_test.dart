import 'package:doggy/features/dog/domain/providers/dog_provider.dart';
import 'package:doggy/features/home/domain/providers/home_provider.dart';
import 'package:doggy/features/home/presentation/screens/home_tab.dart';
import 'package:doggy/features/household/domain/providers/household_provider.dart';
import 'package:doggy/features/walk/data/models/walk_model.dart';
import 'package:doggy/features/walk/domain/providers/walk_provider.dart';
import 'package:doggy/features/walk/presentation/screens/today_meets_screen.dart';
import 'package:doggy/features/walk/presentation/widgets/walk_meet_dog_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final count in [5, 10, 20, 30]) {
    testWidgets('$count마리를 만나도 홈은 5마리만 표시하고 전체 보기에서 마지막까지 확인한다', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(320, 700));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final dogs = [
        for (var i = 1; i <= count; i++)
          WalkMeetDog(
            id: i,
            name: i == count
                ? '만남$count 이름이 아주 긴 마지막 강아지 친구'
                : '만남${i.toString().padLeft(2, '0')} 강아지',
            breed: i == count ? '시베리안 허스키' : '푸들',
            warnings: i == 1 ? ['BITING', 'BARKING'] : [],
          ),
      ];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            myDogsProvider.overrideWith((ref) async => []),
            myHouseholdProvider.overrideWith((ref) async => null),
            todayDogCaloriesProvider.overrideWith((ref) async => {}),
            walkIndexProvider.overrideWith((ref) async => {}),
            walkForecastProvider.overrideWith((ref) async => []),
            todayWalkStatsProvider.overrideWith(
              (ref) async => TodayWalkStats(
                totalDistanceMeters: 10,
                totalDurationSeconds: 60,
                walkCount: 1,
              ),
            ),
            todayMeetsProvider.overrideWith(
              (ref) async => TodayWalkMeets(
                meets: [
                  WalkMeet(
                    metAt: DateTime.now()
                        .subtract(const Duration(hours: 1))
                        .toIso8601String(),
                    user: WalkMeetUser(id: 100, nickname: '보호자'),
                    dogs: [dogs.first],
                  ),
                  WalkMeet(
                    metAt: DateTime.now().toIso8601String(),
                    user: WalkMeetUser(id: 100, nickname: '보호자'),
                    dogs: dogs,
                  ),
                ],
              ),
            ),
          ],
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.3)),
              child: child!,
            ),
            home: const HomeTab(),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('오늘 만난 강아지들'), 250);
      expect(find.byType(WalkMeetDogTile), findsNWidgets(5));
      expect(find.text('⚠️ 물림 주의'), findsOneWidget);
      expect(find.text('⚠️ 짖음 주의'), findsOneWidget);
      if (count == 5) {
        expect(find.text('전체 보기 (5마리)'), findsNothing);
      } else {
        expect(find.text(dogs[5].name), findsNothing);
        await tester.ensureVisible(find.text('전체 보기 ($count마리)'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('전체 보기 ($count마리)'));
        await tester.pumpAndSettle();
        expect(find.text('오늘 $count마리 만났어요'), findsOneWidget);
        await tester.scrollUntilVisible(find.text(dogs.last.name), 300);
        expect(find.text(dogs.last.name), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.byType(WalkMeetDogTile), findsNWidgets(5));
      }
      await tester.scrollUntilVisible(find.text('산책 시작'), 180);
      expect(find.text('산책 시작'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('전체 만남 화면은 빈 상태와 실패 후 재시도를 처리한다', (tester) async {
    var attempts = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          todayMeetsProvider.overrideWith((ref) async {
            if (++attempts == 1) throw Exception('offline');
            return const TodayWalkMeets();
          }),
        ],
        child: const MaterialApp(home: TodayMeetsScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('만남 기록 다시 불러오기'), findsOneWidget);
    await tester.tap(find.text('만남 기록 다시 불러오기'));
    await tester.pumpAndSettle();
    expect(find.text('오늘은 아직 만난 강아지가 없어요 🐾'), findsOneWidget);
    expect(attempts, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('일부 만남 조회가 실패해도 전체 화면에서 성공한 강아지를 유지한다', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          todayMeetsProvider.overrideWith(
            (ref) async => TodayWalkMeets(
              failedSessionCount: 1,
              meets: [
                WalkMeet(
                  metAt: DateTime.now().toIso8601String(),
                  user: WalkMeetUser(id: 1, nickname: '보호자'),
                  dogs: [WalkMeetDog(id: 1, name: '보리', warnings: [])],
                ),
              ],
            ),
          ),
        ],
        child: const MaterialApp(home: TodayMeetsScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('보리'), findsOneWidget);
    expect(find.text('일부 산책의 만남 기록을 불러오지 못했어요.'), findsOneWidget);
    expect(find.text('다시 불러오기'), findsOneWidget);
  });
}
