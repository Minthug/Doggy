import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/providers/monthly_medal_provider.dart';
import '../../domain/providers/walk_provider.dart';
import '../widgets/monthly_medal_card.dart';
import '../widgets/monthly_walk_medal.dart';
import '../widgets/walk_milestones_section.dart';

class MonthlyMedalsScreen extends ConsumerWidget {
  const MonthlyMedalsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final medals = ref.watch(monthlyMedalsProvider);
    final preview = ref.watch(monthlyMedalPreviewProvider);
    return Scaffold(
      backgroundColor: const Color(0xFFF6F8F3),
      appBar: AppBar(
        title: const Text('산책 메달함'),
        backgroundColor: Colors.white,
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(monthlyWalkStatsProvider);
          ref.invalidate(monthlyMedalsProvider);
          ref.invalidate(walkMilestonesProvider);
          try {
            await Future.wait([
              ref.read(monthlyMedalsProvider.future),
              ref.read(walkMilestonesProvider.future),
            ]);
          } catch (_) {
            // 각 메달 영역에서 실패 안내와 재시도 버튼을 보여준다.
          }
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              '함께 쌓아온 산책의 기억',
              style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              '첫 산책부터 매달의 목표까지, 함께한 순간을 모아요.',
              style: TextStyle(color: Color(0xFF607164)),
            ),
            const SizedBox(height: 24),
            const WalkMilestonesSection(),
            const SizedBox(height: 28),
            const Text(
              '월간 메달',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            const MonthlyMedalCard(showCollectionLink: false),
            if (preview) ...[
              const SizedBox(height: 16),
              const Text(
                '아래 메달은 디자인 검토용 지급 예시입니다.\n산책 거리와 목표 진행률은 실제 기록이에요.',
                style: TextStyle(fontSize: 12, color: Color(0xFF607164)),
              ),
            ],
            const SizedBox(height: 28),
            medals.when(
              data: (items) {
                if (items.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 28),
                    child: Text(
                      '첫 메달을 기다리고 있어요.\n반려견과 함께 이번 달 목표를 채워보세요.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xFF607164)),
                    ),
                  );
                }
                final years = items.map((m) => m.year).toSet().toList()
                  ..sort((a, b) => b.compareTo(a));
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '모은 메달 ${items.length}개',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    for (final year in years) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 20, bottom: 12),
                        child: Text(
                          '$year년',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      LayoutBuilder(
                        builder: (context, constraints) => Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: items
                              .where((m) => m.year == year)
                              .map(
                                (medal) => SizedBox(
                                  width: (constraints.maxWidth - 12) / 2,
                                  child: Card(
                                    color: Colors.white,
                                    elevation: 0,
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(12),
                                      onTap: () => showMonthlyWalkMedal(
                                        context,
                                        medal,
                                        showCollectionAction: false,
                                        preview: preview,
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 16,
                                          horizontal: 8,
                                        ),
                                        child: Column(
                                          children: [
                                            WalkMedalArt(
                                              year: medal.year,
                                              month: medal.month,
                                              size: 112,
                                            ),
                                            const SizedBox(height: 12),
                                            Text(
                                              '${medal.month}월 목표 달성',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                            Text(
                                              '${medal.dogName}와 함께',
                                              textAlign: TextAlign.center,
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: Color(0xFF607164),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ),
                    ],
                  ],
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => Center(
                child: TextButton(
                  onPressed: () => ref.invalidate(monthlyMedalsProvider),
                  child: const Text('메달함 다시 불러오기'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
