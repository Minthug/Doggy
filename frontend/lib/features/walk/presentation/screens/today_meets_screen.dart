import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/providers/walk_provider.dart';
import '../widgets/walk_meet_dog_tile.dart';

class TodayMeetsScreen extends ConsumerWidget {
  const TodayMeetsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final meets = ref.watch(todayMeetsProvider);
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: const Text('오늘 만난 강아지들'),
        backgroundColor: Colors.white,
      ),
      body: meets.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: TextButton(
            onPressed: () => ref.invalidate(todayMeetsProvider),
            child: const Text('만남 기록 다시 불러오기'),
          ),
        ),
        data: (result) {
          final dogs = result.dogs;
          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(walkHistoryProvider);
              ref.invalidate(todayMeetsProvider);
              try {
                await ref.read(todayMeetsProvider.future);
              } catch (_) {}
            },
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              itemCount: dogs.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '오늘 ${dogs.length}마리 만났어요',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          '최근 만난 순 · 같은 강아지는 한 번만 표시해요',
                          style: TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                        if (result.failedSessionCount > 0) ...[
                          const SizedBox(height: 12),
                          const Text(
                            '일부 산책의 만남 기록을 불러오지 못했어요.',
                            style: TextStyle(color: Colors.grey),
                          ),
                          TextButton(
                            onPressed: () => ref.invalidate(todayMeetsProvider),
                            child: const Text('다시 불러오기'),
                          ),
                        ],
                        if (dogs.isEmpty && result.failedSessionCount == 0)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 32),
                            child: Text(
                              result.meets.isEmpty
                                  ? '오늘은 아직 만난 강아지가 없어요 🐾'
                                  : '등록된 강아지 정보가 없어요',
                              style: const TextStyle(color: Colors.grey),
                            ),
                          ),
                      ],
                    ),
                  );
                }
                return Card(
                  color: Colors.white,
                  elevation: 0,
                  margin: const EdgeInsets.only(bottom: 8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: WalkMeetDogTile(dog: dogs[index - 1]),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
