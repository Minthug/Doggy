import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/providers/household_change_provider.dart';
import '../../../dog/domain/providers/dog_provider.dart';
import '../../data/models/monthly_walk_medal.dart';
import '../../data/models/walk_milestone.dart';
import '../../data/repositories/walk_repository.dart';
import 'walk_provider.dart';

// 검토용 실행 파일에서만 켠다. 실제 앱은 서버가 지급한 메달을 조회한다.
final monthlyMedalPreviewProvider = Provider<bool>((ref) => false);

final walkMilestonesProvider = FutureProvider<List<WalkMilestone>>((ref) async {
  await ref.watch(walkHistoryProvider.future);
  return ref.watch(walkRepositoryProvider).checkWalkMilestones();
});

final monthlyMedalProgressProvider = FutureProvider<MonthlyMedalProgress>((
  ref,
) async {
  final change = ref.watch(householdChangeProvider);
  if (change != null) {
    ref.state = const AsyncLoading();
    await change;
  }
  await ref.watch(monthlyWalkStatsProvider.future);
  await ref.watch(myDogsProvider.future);
  return ref.watch(walkRepositoryProvider).checkMonthlyMedal();
});

final monthlyMedalsProvider = FutureProvider<List<MonthlyWalkMedal>>((
  ref,
) async {
  await ref.watch(monthlyMedalProgressProvider.future);
  return ref.watch(walkRepositoryProvider).getMonthlyMedals();
});
