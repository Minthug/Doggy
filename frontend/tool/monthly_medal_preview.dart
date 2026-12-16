// 실제 앱과 로그인 계정으로 기능 배치를 검토한다. 메달 지급 예시만 로컬에서 만든다.
import 'package:doggy/features/dog/domain/providers/dog_provider.dart';
import 'package:doggy/features/walk/data/models/monthly_walk_medal.dart';
import 'package:doggy/features/walk/data/models/walk_milestone.dart';
import 'package:doggy/features/walk/domain/breed_walk_guide.dart';
import 'package:doggy/features/walk/domain/providers/monthly_medal_provider.dart';
import 'package:doggy/features/walk/domain/providers/walk_provider.dart';
import 'package:doggy/main.dart' as app;
import 'package:flutter/foundation.dart';

Future<void> main() async {
  if (!kDebugMode) throw StateError('메달 검토는 debug 빌드에서만 실행합니다.');
  await app.startDoggy(
    overrides: [
      monthlyMedalPreviewProvider.overrideWithValue(true),
      walkMilestonesProvider.overrideWith(
        (ref) async => [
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
      ),
      monthlyMedalProgressProvider.overrideWith((ref) async {
        final stats = await ref.watch(monthlyWalkStatsProvider.future);
        final dogs = [...await ref.watch(myDogsProvider.future)]
          ..sort((a, b) => a.id.compareTo(b.id));
        final dog = dogs.isEmpty ? null : dogs.first;
        final now = DateTime.now();
        final days = DateTime(now.year, now.month + 1, 0).day;
        final guide = getWalkGuide(breed: dog?.breed, weightKg: dog?.weightKg);
        final target = dog == null
            ? 0
            : (guide.minDistanceKm * 1000 * days).round();
        return MonthlyMedalProgress(
          year: now.year,
          month: now.month,
          dogName: dog?.name,
          targetMeters: target,
          distanceMeters: stats.totalDistanceMeters,
        );
      }),
      monthlyMedalsProvider.overrideWith((ref) async {
        final progress = await ref.watch(monthlyMedalProgressProvider.future);
        if (!progress.hasGoal) return [];
        return [
          for (final offset in [0, 3, 6, 9])
            MonthlyWalkMedal(
              id: -offset - 1,
              year: DateTime(progress.year, progress.month - offset).year,
              month: DateTime(progress.year, progress.month - offset).month,
              dogName: progress.dogName!,
              targetMeters: progress.targetMeters,
              distanceMeters: progress.targetMeters,
              earnedAt: DateTime(
                progress.year,
                progress.month - offset,
                offset == 0 ? DateTime.now().day : 26,
              ),
            ),
        ];
      }),
    ],
  );
}
