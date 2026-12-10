import 'package:dio/dio.dart';
import 'package:doggy/core/naver_map_init.dart';
import 'package:doggy/features/home/data/models/user_profile_model.dart';
import 'package:doggy/features/home/domain/providers/home_provider.dart';
import 'package:doggy/features/walk/data/models/walk_model.dart';
import 'package:doggy/features/walk/data/repositories/walk_repository.dart';
import 'package:doggy/features/walk/domain/providers/walk_provider.dart';
import 'package:doggy/features/walk/presentation/screens/dog_trace_map_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

class _MapRepository extends WalkRepository {
  _MapRepository() : super(Dio());
  final scopes = <MarkingSpotMapScope>[];
  final bounds = <NLatLngBounds>[];

  @override
  Future<List<MarkingSpotMapItem>> getMapMarkingSpots({
    required double south,
    required double west,
    required double north,
    required double east,
    required int days,
    required MarkingSpotMapScope scope,
  }) async {
    scopes.add(scope);
    bounds.add(
      NLatLngBounds(
        southWest: NLatLng(south, west),
        northEast: NLatLng(north, east),
      ),
    );
    return const [
      MarkingSpotMapItem(id: 1, lat: 37.218, lng: 126.944, familyDogCount: 1),
      MarkingSpotMapItem(
        id: 2,
        lat: 37.219,
        lng: 126.945,
        familyDogCount: 1,
        otherDogCount: 1,
      ),
      MarkingSpotMapItem(
        id: 3,
        lat: 37.22,
        lng: 126.946,
        familyDogCount: 0,
        otherDogCount: 1,
      ),
    ];
  }
}

Future<void> _waitFor(WidgetTester tester, bool Function() ready) async {
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 250));
    if (ready()) return;
  }
  fail('지도 상태가 10초 안에 준비되지 않았습니다');
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(initNaverMap);

  testWidgets('Android: 실제 지도의 범위 조회와 필터 및 탭 복귀', (tester) async {
    final repository = _MapRepository();
    final active = ValueNotifier(true);
    addTearDown(active.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          walkRepositoryProvider.overrideWithValue(repository),
          userProfileProvider.overrideWith(
            (ref) async => UserProfile(
              id: 1,
              nickname: '테스트 보호자',
              homeLat: 37.218,
              homeLng: 126.944,
              address: '테스트 동네',
            ),
          ),
          walkHistoryProvider.overrideWith((ref) async => []),
          familyMapWalkDetailsProvider.overrideWith(
            (ref, days) async => [
              WalkDetail.fromJson({
                'id': 1,
                'status': 'COMPLETED',
                'routeGeoJson':
                    '{"type":"LineString","coordinates":[[126.943,37.217],[126.944,37.218],[126.946,37.22]]}',
              }),
            ],
          ),
          todayWalkStatsProvider.overrideWith(
            (ref) async => TodayWalkStats.fromJson({
              'totalDistanceMeters': 500,
              'totalDurationSeconds': 300,
              'walkCount': 1,
            }),
          ),
        ],
        child: MaterialApp(
          home: ValueListenableBuilder<bool>(
            valueListenable: active,
            builder: (_, visible, _) => DogTraceMapScreen(active: visible),
          ),
        ),
      ),
    );
    await _waitFor(
      tester,
      () => find.text('우리 강아지 마킹 스팟 2곳').evaluate().isNotEmpty,
    );
    expect(find.byType(NaverMap), findsOneWidget);
    // 최초 주소 기반 범위 이후 네이티브 카메라의 실제 범위로 다시 조회한다.
    await _waitFor(
      tester,
      () => repository.bounds.any(
        (bounds) =>
            (bounds.northEast.latitude - bounds.southWest.latitude - .03)
                .abs() >
            .0001,
      ),
    );
    await tester.tap(find.text('다른 강아지'));
    await _waitFor(
      tester,
      () => find.text('다른 강아지 마킹 스팟 2곳').evaluate().isNotEmpty,
    );
    expect(repository.scopes.last, MarkingSpotMapScope.others);
    expect(find.text('우리 가족 산책 경로 · 초록 선'), findsNothing);
    await tester.tap(find.text('전체'));
    await _waitFor(
      tester,
      () => find.text('전체 마킹 스팟 3곳').evaluate().isNotEmpty,
    );
    active.value = false;
    await tester.pump();
    final requests = repository.scopes.length;
    await tester.pump(const Duration(seconds: 1));
    expect(repository.scopes.length, requests);
    active.value = true;
    await _waitFor(tester, () => repository.scopes.length > requests);
    expect(repository.scopes.last, MarkingSpotMapScope.all);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
