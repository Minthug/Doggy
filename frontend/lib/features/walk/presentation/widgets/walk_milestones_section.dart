import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/models/walk_milestone.dart';
import '../../domain/providers/monthly_medal_provider.dart';
import 'monthly_walk_medal.dart';

class WalkMilestonesSection extends ConsumerWidget {
  const WalkMilestonesSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final medals = ref.watch(walkMilestonesProvider);
    final preview = ref.watch(monthlyMedalPreviewProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '시작 메달',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 6),
        Text(
          preview ? '디자인 검토용 예시입니다.' : '내가 완료한 산책으로 쌓는 작은 성취',
          style: const TextStyle(fontSize: 12, color: Color(0xFF607164)),
        ),
        const SizedBox(height: 12),
        medals.when(
          data: (items) => LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 350 ? 3 : 2;
              final width =
                  (constraints.maxWidth - 10 * (columns - 1)) / columns;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: items
                    .map(
                      (medal) => SizedBox(
                        width: width,
                        child: Card(
                          color: Colors.white,
                          elevation: 0,
                          margin: EdgeInsets.zero,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => showWalkMilestone(
                              context,
                              medal,
                              preview: preview,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 16,
                              ),
                              child: Column(
                                children: [
                                  WalkMilestoneMedalArt(medal: medal, size: 80),
                                  const SizedBox(height: 10),
                                  Text(
                                    medal.title,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    medal.earned ? '획득' : medal.progressText,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: medal.earned
                                          ? const Color(0xFF388E3C)
                                          : const Color(0xFF607164),
                                    ),
                                  ),
                                  if (!medal.earned) ...[
                                    const SizedBox(height: 8),
                                    LinearProgressIndicator(
                                      value: medal.progress,
                                      minHeight: 4,
                                      borderRadius: BorderRadius.circular(2),
                                      color: const Color(0xFF388E3C),
                                      backgroundColor: const Color(0xFFEDF1EA),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    )
                    .toList(),
              );
            },
          ),
          loading: () => const LinearProgressIndicator(),
          error: (_, _) => TextButton(
            onPressed: () => ref.invalidate(walkMilestonesProvider),
            child: const Text('시작 메달 다시 불러오기'),
          ),
        ),
      ],
    );
  }
}

Future<bool?> showWalkMilestone(
  BuildContext context,
  WalkMilestone medal, {
  bool showCollectionAction = false,
  bool preview = false,
}) => showDialog<bool>(
  context: context,
  builder: (context) => AlertDialog(
    backgroundColor: Colors.white,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    title: Text(
      preview
          ? '시작 메달 미리보기'
          : medal.earned
          ? '새로운 시작을 축하해요!'
          : '다음 메달을 향해',
      textAlign: TextAlign.center,
    ),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          WalkMilestoneMedalArt(medal: medal, size: 156, interactive: true),
          const SizedBox(height: 8),
          const Text(
            '터치하거나 좌우로 밀어 돌려보세요',
            style: TextStyle(fontSize: 11, color: Color(0xFF607164)),
          ),
          const SizedBox(height: 20),
          Text(
            medal.title,
            style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            medal.earned ? '함께한 산책이 새로운 추억으로 남았어요.' : medal.condition,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: Color(0xFF607164)),
          ),
          const SizedBox(height: 16),
          if (medal.earnedAt case final date?)
            Text(
              '${date.year}.${date.month.toString().padLeft(2, '0')}.${date.day.toString().padLeft(2, '0')} 획득',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            )
          else ...[
            Text(
              medal.progressText,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            LinearProgressIndicator(
              value: medal.progress,
              minHeight: 6,
              color: const Color(0xFF388E3C),
              backgroundColor: const Color(0xFFEDF1EA),
            ),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('닫기'),
      ),
      if (showCollectionAction)
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('메달함 보기'),
        ),
    ],
  ),
);
