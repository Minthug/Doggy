// Run manually: flutter test --update-goldens tool/marking_scent_preview.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:doggy/features/walk/presentation/widgets/marking_dog_chart.dart';
import 'package:doggy/features/walk/presentation/widgets/dog_face_icon.dart';
import 'package:doggy/features/walk/presentation/widgets/marking_scent_notice.dart';

void main() {
  testWidgets('세 단계의 흔적 표시 비교 이미지', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1020, 430));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final font = FontLoader('NanumSquareRound')
      ..addFont(rootBundle.load('assets/fonts/NanumSquareRoundR.ttf'));
    await font.load();
    final now = DateTime.now();
    final recent = now.subtract(const Duration(hours: 2)).toIso8601String();
    final old = now.subtract(const Duration(days: 4)).toIso8601String();
    final rain = now.subtract(const Duration(hours: 1)).toIso8601String();
    final stages = [
      (
        title: '1 · 선명함',
        description: '최근 마킹 · 이후 비 관측 없음',
        visit: recent,
        rain: null,
      ),
      (
        title: '2 · 조금 옅음',
        description: '마킹 이후 비 관측 또는 3일 경과',
        visit: recent,
        rain: rain,
      ),
      (
        title: '3 · 많이 옅음',
        description: '마킹 후 3일 이상 경과 + 비 관측',
        visit: old,
        rain: rain,
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(fontFamily: 'NanumSquareRound'),
        home: Scaffold(
          backgroundColor: const Color(0xFFF1F5EE),
          body: RepaintBoundary(
            key: const Key('preview'),
            child: ColoredBox(
              color: const Color(0xFFF1F5EE),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '마킹 흔적 · 단계별 표시 미리보기',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final stage in stages)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(right: 12),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(18),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        stage.title,
                                        style: const TextStyle(
                                          fontSize: 19,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        stage.description,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Colors.black54,
                                        ),
                                      ),
                                      const SizedBox(height: 16),
                                      Center(
                                        child: Opacity(
                                          opacity: markingScentOpacity(
                                            lastVisitedAt: stage.visit,
                                            lastRainAt: stage.rain,
                                          ),
                                          child: Image.asset(
                                            'assets/markers/marking_spot_paw.png',
                                            width: 52,
                                            height: 60,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 18),
                                      const Text(
                                        '5마리의 흔적이 보여요',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      MarkingDogChart(
                                        dogCount: 5,
                                        lastVisitedAt: stage.visit,
                                        lastRainAt: stage.rain,
                                      ),
                                      const SizedBox(height: 12),
                                      const Text(
                                        '내 동네 2km · 마킹 스팟 1위 · 5마리',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: Colors.black54,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      '화면 표현을 위한 단계이며, 실제 냄새 농도나 소멸 여부를 뜻하지 않습니다.',
                      style: TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(() async {
      final context = tester.element(find.byKey(const Key('preview')));
      await Future.wait([
        for (final breed in DogFaceIcon.breeds.take(5))
          precacheImage(AssetImage('assets/dog_faces/$breed.png'), context),
        precacheImage(
          const AssetImage('assets/markers/marking_spot_paw.png'),
          context,
        ),
      ]);
    });
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byKey(const Key('preview')),
      matchesGoldenFile('../output/previews/marking-scent-stages.png'),
    );
  });
}
