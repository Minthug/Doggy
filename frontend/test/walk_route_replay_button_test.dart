import 'dart:async';

import 'package:doggy/features/walk/presentation/widgets/walk_route_replay_button.dart';
import 'package:doggy/features/walk/presentation/widgets/walk_route_overlays.dart';
import 'package:flutter/material.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';
import 'package:flutter_test/flutter_test.dart';

List<NPathOverlay> _paths() => [
  NPathOverlay(
    id: 'first',
    coords: [const NLatLng(0, 0), const NLatLng(0, .001)],
    progress: 1,
  ),
  NPathOverlay(
    id: 'after-pause',
    coords: [const NLatLng(0, 1), const NLatLng(0, 1.003)],
    progress: 1,
  ),
];

Future<void> _open(
  WidgetTester tester,
  List<NPathOverlay> paths, {
  Future<void> Function()? onPrepare,
  bool disableAnimations = false,
  NMarker? walker,
  List<NMarker> spots = const [],
  List<NMarker> footprints = const [],
}) => tester.pumpWidget(
  MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: disableAnimations),
      child: Scaffold(
        body: WalkRouteReplayButton(
          paths: paths,
          walker: walker ?? NMarker(id: 'dog', position: const NLatLng(0, 0)),
          spots: spots,
          footprints: footprints,
          onPrepare: onPrepare ?? () async {},
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('거리 비율로 구간을 차례로 재생하고 전체 경로로 끝난다', (tester) async {
    final paths = _paths();
    final walker = NMarker(id: 'dog', position: const NLatLng(0, 0));
    final spots = [
      NMarker(id: 'one', position: const NLatLng(0, .001)),
      NMarker(id: 'two', position: const NLatLng(0, 1.003)),
    ];
    await _open(tester, paths, walker: walker, spots: spots);
    await tester.tap(find.text('산책 다시보기'));
    await tester.pump();
    expect(paths.map((path) => path.progress), [0, 0]);
    expect(walker.isVisible, isTrue);
    expect(spots.map((spot) => spot.isVisible), [false, false]);
    await tester.pump(const Duration(seconds: 3));
    expect(paths.first.progress, 1);
    expect(paths.last.progress, closeTo(1 / 3, .01));
    expect(paths.last.coords.first.longitude, 1);
    expect(walker.position.longitude, closeTo(1.001, .00001));
    expect(spots.map((spot) => spot.isVisible), [true, false]);
    await tester.pump(const Duration(milliseconds: 4200));
    await tester.pump(const Duration(milliseconds: 16));
    expect(paths.map((path) => path.progress), [1, 1]);
    expect(find.text('다시 재생'), findsOneWidget);
    expect(walker.position.longitude, closeTo(1.003, .00001));
    expect(walker.isVisible, isFalse);
    expect(spots.every((spot) => spot.isVisible), isTrue);
    await tester.tap(find.text('다시 재생'));
    await tester.pump();
    expect(paths.first.progress, 0);
    await tester.tap(find.text('재생 중지'));
    await tester.pump();
    expect(paths.map((path) => path.progress), [1, 1]);
    expect(walker.isVisible, isFalse);
    expect(spots.every((spot) => spot.isVisible), isTrue);
    await tester.pump(const Duration(seconds: 7));
    expect(paths.last.progress, 1);
  });

  testWidgets('발자국이 번갈아 찍히고 서서히 사라져도 초록 경로는 남는다', (tester) async {
    final paths = [
      NPathOverlay(
        id: 'north',
        coords: [const NLatLng(0, 0), const NLatLng(.001, 0)],
        progress: 1,
      ),
    ];
    final footprints = createWalkReplayFootprints();
    final walker = createWalkReplayWalker();
    await _open(tester, paths, walker: walker, footprints: footprints);
    await tester.tap(find.text('산책 다시보기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));
    expect(footprints[0].isVisible, isTrue);
    expect(footprints[1].isVisible, isTrue);
    expect(footprints[0].anchor.x, .2);
    expect(footprints[1].anchor.x, .8);
    expect(footprints[0].angle, closeTo(350, .01));
    expect(footprints[1].angle, closeTo(10, .01));
    final firstAlpha = footprints[0].alpha;
    final firstPosition = footprints[0].position;
    await tester.pump(const Duration(milliseconds: 360));
    expect(footprints[0].alpha, lessThan(firstAlpha));
    expect(footprints[0].position, firstPosition);
    await tester.pump(const Duration(milliseconds: 660));
    expect(footprints[0].isVisible, isFalse);
    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(milliseconds: 16));
    expect(paths.every((path) => path.progress == 1), isTrue);
    expect(footprints.every((footprint) => !footprint.isVisible), isTrue);
    expect(walker.isVisible, isFalse);
    await tester.tap(find.text('다시 재생'));
    await tester.pump();
    expect(footprints.first.alpha, 1);
    await tester.tap(find.text('재생 중지'));
    await tester.pump();
    expect(footprints.every((footprint) => !footprint.isVisible), isTrue);
    expect(paths.every((path) => path.progress == 1), isTrue);
  });

  testWidgets('지도 준비 중 취소하거나 화면을 닫으면 재생하지 않는다', (tester) async {
    final paths = _paths();
    final ready = Completer<void>();
    await _open(tester, paths, onPrepare: () => ready.future);
    await tester.tap(find.text('산책 다시보기'));
    await tester.pump();
    await tester.tap(find.text('준비 중…'));
    await tester.pump();
    ready.complete();
    await tester.pump(const Duration(seconds: 1));
    expect(paths.map((path) => path.progress), [1, 1]);
    await tester.tap(find.text('산책 다시보기'));
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 7));
    expect(tester.takeException(), isNull);
  });

  testWidgets('경로가 없으면 비활성화하고 모션 줄이기는 즉시 전체를 표시한다', (tester) async {
    await _open(tester, []);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    final paths = _paths();
    final footprints = createWalkReplayFootprints();
    await _open(tester, paths, disableAnimations: true, footprints: footprints);
    await tester.tap(find.text('산책 다시보기'));
    await tester.pump();
    expect(paths.map((path) => path.progress), [1, 1]);
    expect(find.text('다시 재생'), findsOneWidget);
    expect(footprints.every((footprint) => !footprint.isVisible), isTrue);
  });
}
