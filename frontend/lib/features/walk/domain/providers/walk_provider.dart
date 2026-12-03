import '../../../../core/providers/household_change_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../dog/domain/providers/dog_provider.dart';
import '../../data/models/walk_model.dart';
import '../../data/repositories/walk_repository.dart';

final walkHistoryProvider = FutureProvider<List<WalkSession>>((ref) async {
  final change = ref.watch(householdChangeProvider);
  if (change != null) {
    ref.state = const AsyncData(<WalkSession>[]);
    ref.state = const AsyncLoading();
    await change;
  }
  return ref.watch(walkRepositoryProvider).getHistory(size: 100);
});

// shortcut: 최근 기록 100개 안에서 조회한다. 3일에 100회 이상 산책하는 가구가 생기면 기간별 API로 전환한다.
final familyMapWalkDetailsProvider = FutureProvider.autoDispose
    .family<List<WalkDetail>, int>((ref, days) async {
      final history = await ref.watch(walkHistoryProvider.future);
      final now = DateTime.now();
      final since = days == 1
          ? DateTime(now.year, now.month, now.day)
          : now.subtract(const Duration(days: 3));
      final sessions = history.where((session) {
        final started = session.startedAtDate;
        return session.status == 'COMPLETED' &&
            !session.detailsPurged &&
            started != null &&
            !started.isBefore(since) &&
            !started.isAfter(now);
      });
      final repository = ref.watch(walkRepositoryProvider);
      return Future.wait(
        sessions.map((session) => repository.getDetail(session.id)),
      );
    });

// 오늘 완료한 가장 최근 산책을 기준으로 만남 흔적을 조회한다.
final latestTodayWalkDetailProvider = FutureProvider<WalkDetail?>((ref) async {
  final history = await ref.watch(walkHistoryProvider.future);
  final today = DateTime.now();
  final completedToday =
      history.where((session) {
        final startedAt = session.startedAtDate;
        return startedAt != null &&
            startedAt.year == today.year &&
            startedAt.month == today.month &&
            startedAt.day == today.day &&
            session.status == 'COMPLETED';
      }).toList()..sort((a, b) {
        final aStarted =
            a.startedAtDate ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bStarted =
            b.startedAtDate ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bStarted.compareTo(aStarted);
      });

  if (completedToday.isEmpty) return null;
  return ref.watch(walkRepositoryProvider).getDetail(completedToday.first.id);
});

final walkTraceDiscoveriesProvider =
    FutureProvider.family<List<WalkTraceDiscovery>, int>((
      ref,
      sessionId,
    ) async {
      final change = ref.watch(householdChangeProvider);
      if (change != null) {
        ref.state = const AsyncLoading();
        await change;
      }
      return ref.watch(walkRepositoryProvider).getTraceDiscoveries(sessionId);
    });

final latestTodayWalkTraceDiscoveriesProvider =
    FutureProvider<List<WalkTraceDiscovery>>((ref) async {
      final detail = await ref.watch(latestTodayWalkDetailProvider.future);
      if (detail == null) return const [];
      return ref.watch(walkTraceDiscoveriesProvider(detail.id).future);
    });

// 이번 달 산책 통계
final monthlyWalkStatsProvider = FutureProvider<MonthlyWalkStats>((ref) async {
  final change = ref.watch(householdChangeProvider);
  if (change != null) {
    ref.state = const AsyncLoading();
    await change;
  }
  final now = DateTime.now();
  return ref.watch(walkRepositoryProvider).getMonthlyStats(now.year, now.month);
});

// 오늘 만난 강아지들 (오늘 완료된 모든 세션 집계)
final todayMeetsProvider = FutureProvider<TodayWalkMeets>((ref) async {
  final history = await ref.watch(walkHistoryProvider.future);
  final today = DateTime.now();

  final todaySessions = history.where((s) {
    if (s.startedAt == null) return false;
    final started = DateTime.parse(s.startedAt!);
    return started.year == today.year &&
        started.month == today.month &&
        started.day == today.day &&
        s.status == 'COMPLETED';
  }).toList();

  if (todaySessions.isEmpty) return const TodayWalkMeets();

  final repo = ref.watch(walkRepositoryProvider);
  final results = await Future.wait(
    todaySessions.map((session) async {
      try {
        return (meets: await repo.getMeets(session.id), failed: false);
      } catch (_) {
        return (meets: <WalkMeet>[], failed: true);
      }
    }),
  );

  return TodayWalkMeets(
    meets: results.expand((result) => result.meets).toList(),
    failedSessionCount: results.where((result) => result.failed).length,
  );
});

// 강아지별 오늘 소모 칼로리 (dogId -> kcal)
// 세션에 dogs가 있으면 참여 강아지에만 귀속, 없으면(구버전) 전체 강아지에 귀속
final todayDogCaloriesProvider = FutureProvider<Map<int, int>>((ref) async {
  final history = await ref.watch(walkHistoryProvider.future);
  final dogs = await ref.watch(myDogsProvider.future);
  final today = DateTime.now();

  final todaySessions = history.where((s) {
    if (s.startedAt == null) return false;
    final started = DateTime.parse(s.startedAt!);
    return started.year == today.year &&
        started.month == today.month &&
        started.day == today.day &&
        s.status == 'COMPLETED';
  }).toList();

  final dogById = {for (final d in dogs) d.id: d};
  final result = <int, int>{};

  void addCalories(int dogId, double weightKg, double minutes) {
    final kcal = (minutes * weightKg * 0.3).round();
    result[dogId] = (result[dogId] ?? 0) + kcal;
  }

  for (final session in todaySessions) {
    final minutes = session.durationSeconds / 60.0;
    if (session.dogs.isNotEmpty) {
      for (final sd in session.dogs) {
        final dog = dogById[sd.id];
        if (dog != null) addCalories(dog.id, dog.weightKg ?? 5.0, minutes);
      }
    } else {
      for (final dog in dogs) {
        addCalories(dog.id, dog.weightKg ?? 5.0, minutes);
      }
    }
  }

  return result;
});

// 오늘 산책 통계만 추출
final todayWalkStatsProvider = FutureProvider<TodayWalkStats>((ref) async {
  final change = ref.watch(householdChangeProvider);
  if (change != null) {
    ref.state = const AsyncLoading();
    await change;
  }
  return ref.watch(walkRepositoryProvider).getTodayStats();
});
