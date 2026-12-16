import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/providers/monthly_medal_provider.dart';
import '../screens/monthly_medals_screen.dart';
import 'monthly_walk_medal.dart';

class MonthlyMedalCard extends ConsumerWidget {
  final bool showCollectionLink;
  const MonthlyMedalCard({super.key, this.showCollectionLink = true});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(monthlyMedalProgressProvider);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: status.when(
        loading: () => const Center(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: CircularProgressIndicator(),
          ),
        ),
        error: (_, _) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('산책 메달을 불러오지 못했어요.'),
            TextButton(
              onPressed: () => ref.invalidate(monthlyMedalProgressProvider),
              child: const Text('다시 시도'),
            ),
          ],
        ),
        data: (value) => Column(
          children: [
            Text(
              '${value.month}월 산책 메달',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            WalkMedalArt(
              year: value.year,
              month: value.month,
              earned: value.medal != null,
              interactive: value.medal != null,
            ),
            const SizedBox(height: 16),
            Text(
              value.medal != null
                  ? '${value.dogName}와 나의 ${value.month}월'
                  : '함께 채우는 한 달',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              value.medal != null
                  ? '월간 목표 달성! 우리의 추억이 메달로 남았어요.'
                  : value.hasGoal
                  ? '월간 최소 목표를 달성하면 메달을 받아요.'
                  : '반려견을 등록하고 첫 메달을 준비해보세요.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: Color(0xFF607164)),
            ),
            if (value.hasGoal && value.medal == null) ...[
              const SizedBox(height: 16),
              LinearProgressIndicator(
                value: value.progress,
                minHeight: 7,
                borderRadius: BorderRadius.circular(4),
                color: const Color(0xFF388E3C),
                backgroundColor: const Color(0xFFEDF1EA),
              ),
              const SizedBox(height: 8),
              Text(
                '${(value.distanceMeters / 1000).toStringAsFixed(1)} / ${(value.targetMeters / 1000).toStringAsFixed(1)}km · ${(value.progress * 100).floor()}%',
                style: const TextStyle(fontSize: 12, color: Color(0xFF607164)),
              ),
            ],
            if (value.medal != null) ...[
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF388E3C),
                    padding: const EdgeInsets.all(14),
                  ),
                  onPressed: () async {
                    final collection = await showMonthlyWalkMedal(
                      context,
                      value.medal!,
                      showCollectionAction: showCollectionLink,
                    );
                    if (collection == true &&
                        context.mounted &&
                        showCollectionLink) {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const MonthlyMedalsScreen(),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.workspace_premium_outlined),
                  label: const Text('이번 달 메달 보기'),
                ),
              ),
            ],
            if (showCollectionLink) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const MonthlyMedalsScreen(),
                  ),
                ),
                icon: const Icon(Icons.collections_bookmark_outlined),
                label: const Text('산책 메달함'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
