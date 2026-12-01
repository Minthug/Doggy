import 'package:doggy/features/walk/data/models/walk_model.dart';
import 'package:doggy/features/walk/presentation/screens/marking_feedback_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _mapKey = ValueKey('feedback-test-map');
const _candidates = [
  MarkingSpotCandidate(
    candidateKey: 'late',
    lat: 37.52,
    lng: 127.12,
    detectedAt: '2026-12-01T15:20:00',
    dwellSeconds: 18,
    nearbyVisitCount: 0,
  ),
  MarkingSpotCandidate(
    candidateKey: 'early',
    lat: 37.51,
    lng: 127.11,
    detectedAt: '2026-12-01T15:00:00',
    dwellSeconds: 36,
    nearbyVisitCount: 0,
  ),
  MarkingSpotCandidate(
    candidateKey: 'middle',
    lat: 37.515,
    lng: 127.115,
    detectedAt: '2026-12-01T15:10:00',
    dwellSeconds: 66,
    nearbyVisitCount: 0,
  ),
];

Future<void> _open(
  WidgetTester tester, {
  required Future<void> Function(Map<String, bool>) onSubmit,
  double textScale = 1,
  ValueChanged<bool>? onClosed,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () async {
                final saved = await showMarkingFeedbackSheet(
                  context,
                  candidates: _candidates,
                  routeGeoJson: null,
                  mapOverride: const ColoredBox(
                    key: _mapKey,
                    color: Colors.green,
                  ),
                  onSubmit: onSubmit,
                );
                onClosed?.call(saved);
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Future<void> _answer(WidgetTester tester, String label) async {
  final chip = find.widgetWithText(ChoiceChip, label);
  await tester.ensureVisible(chip);
  await tester.tap(chip);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('큰 지도에서 시간순으로 확인하고 후보 키를 유지해 저장한다', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Map<String, bool>? saved;
    await _open(tester, onSubmit: (answers) async => saved = answers);

    expect(tester.getSize(find.byKey(_mapKey)).height, greaterThan(300));
    expect(find.text('전체 경로'), findsOneWidget);
    expect(find.textContaining('15:00 무렵'), findsOneWidget);
    expect(find.textContaining('15:20 무렵'), findsNothing);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '다음 장소'))
          .onPressed,
      isNull,
    );
    await _answer(tester, '했어요');
    await tester.tap(find.text('다음 장소'));
    await tester.pumpAndSettle();
    expect(find.textContaining('15:10 무렵'), findsOneWidget);
    await _answer(tester, '아니에요');
    await tester.tap(find.text('다음 장소'));
    await tester.pumpAndSettle();
    expect(find.textContaining('15:20 무렵'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '확인 저장'))
          .onPressed,
      isNull,
    );
    await _answer(tester, '했어요');
    await tester.ensureVisible(find.widgetWithText(ChoiceChip, '1번'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, '1번'));
    await tester.pumpAndSettle();
    expect(find.textContaining('15:00 무렵'), findsOneWidget);
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '했어요'))
          .selected,
      isTrue,
    );
    await tester.ensureVisible(find.widgetWithText(ChoiceChip, '3번'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, '3번'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('확인 저장'));
    await tester.pumpAndSettle();

    expect(saved, {'early': true, 'middle': false, 'late': true});
    expect(_candidates.first.candidateKey, 'late');
    expect(tester.takeException(), isNull);
  });

  testWidgets('작은 화면과 큰 글씨에서도 세 곳에 답하고 저장한다', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Map<String, bool>? saved;
    await _open(
      tester,
      textScale: 1.4,
      onSubmit: (answers) async => saved = answers,
    );
    for (var index = 0; index < 3; index++) {
      await _answer(tester, '아니에요');
      await tester.tap(find.text(index == 2 ? '확인 저장' : '다음 장소'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    expect(saved, {'early': false, 'middle': false, 'late': false});
  });

  testWidgets('저장 실패 시 답변을 유지하고 다시 저장할 수 있다', (tester) async {
    var attempts = 0;
    await _open(
      tester,
      onSubmit: (answers) async {
        attempts++;
        if (attempts == 1) throw Exception('offline');
        expect(answers, {'early': true, 'middle': true, 'late': true});
      },
    );
    for (var index = 0; index < 3; index++) {
      await _answer(tester, '했어요');
      await tester.tap(find.text(index == 2 ? '확인 저장' : '다음 장소'));
      await tester.pumpAndSettle();
    }
    expect(find.text('저장하지 못했어요. 다시 시도해주세요'), findsOneWidget);
    expect(find.text('3/3곳 확인'), findsOneWidget);
    await tester.tap(find.text('확인 저장'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text('산책의 흔적'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('나중에 확인을 선택하면 답변을 전송하지 않는다', (tester) async {
    var submissions = 0;
    bool? saved;
    await _open(
      tester,
      onSubmit: (_) async {
        submissions++;
      },
      onClosed: (value) => saved = value,
    );
    await _answer(tester, '했어요');
    await tester.tap(find.text('이번에는 건너뛰기'));
    await tester.pumpAndSettle();
    expect(submissions, 0);
    expect(saved, isFalse);
  });
}
