import 'dart:async';
import 'package:dio/dio.dart';
import 'package:doggy/features/home/data/models/user_profile_model.dart';
import 'package:doggy/features/home/domain/providers/home_provider.dart';
import 'package:doggy/features/walk/data/models/walk_model.dart';
import 'package:doggy/features/walk/data/repositories/walk_repository.dart';
import 'package:doggy/features/walk/domain/providers/walk_provider.dart';
import 'package:doggy/features/walk/presentation/screens/dog_trace_map_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _spots = [
  MarkingSpotMapItem(id: 11, lat: 37.3, lng: 127, familyDogCount: 1),
  MarkingSpotMapItem(id: 12, lat: 37.301, lng: 127, familyDogCount: 2),
  MarkingSpotMapItem(id: 13, lat: 37.302, lng: 127, familyDogCount: 0),
];

class _Repository extends WalkRepository {
  _Repository() : super(Dio());
  final daysRequested = <int>[];
  bool failNext = false;
  int routeRequests = 0;
  int? detailRequested;
  final walkDetailsRequested = <int>[];
  Completer<List<MarkingSpotMapItem>>? pendingToday;

  @override
  Future<WalkDetail> getDetail(int sessionId) async {
    walkDetailsRequested.add(sessionId);
    return WalkDetail.fromJson({
      'id': sessionId,
      'status': 'COMPLETED',
      'routeGeoJson':
          '{"type":"LineString","coordinates":[[127,37.3],[127.001,37.301]]}',
    });
  }

  @override
  Future<List<MarkingSpotMapItem>> getNearbyMarkingSpots(
    double lat,
    double lng, {
    required int days,
  }) async {
    daysRequested.add(days);
    if (failNext) {
      failNext = false;
      throw StateError('offline');
    }
    if (days == 1 && pendingToday != null) return pendingToday!.future;
    return _spots;
  }

  @override
  Future<List<WalkTraceDiscovery>> getTraceDiscoveries(int sessionId) async {
    routeRequests++;
    throw StateError(
      'Other dogs routes must not be requested for marking spots',
    );
  }

  @override
  Future<MarkingSpotDetail> getMarkingSpotDetail(int spotId) async {
    detailRequested = spotId;
    return MarkingSpotDetail.fromJson({
      'id': spotId,
      'lat': 37.3,
      'lng': 127.0,
      'visitCount': 2,
      'visits': [
        {
          'id': 1,
          'familyDog': true,
          'dog': {'id': 1, 'name': 'B강아지'},
        },
        {
          'id': 2,
          'familyDog': false,
          'dog': {'id': 2, 'name': 'A강아지'},
        },
      ],
    });
  }
}

Future<void> _open(
  WidgetTester tester,
  _Repository repository, {
  double scale = 1,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        walkRepositoryProvider.overrideWithValue(repository),
        userProfileProvider.overrideWith(
          (ref) async => UserProfile(
            id: 18,
            nickname: 'B보호자',
            address: '테스트 지역',
            homeLat: 37.3,
            homeLng: 127,
          ),
        ),
        familyMapWalkDetailsProvider.overrideWith(
          (ref, days) async => [
            WalkDetail.fromJson({
              'id': 17,
              'distanceMeters': 5000,
              'durationSeconds': 3800,
              'status': 'COMPLETED',
            }),
          ],
        ),
        todayWalkStatsProvider.overrideWith(
          (ref) async => TodayWalkStats.fromJson({
            'totalDistanceMeters': 5000,
            'totalDurationSeconds': 3800,
            'walkCount': 1,
          }),
        ),
      ],
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: DogTraceMapScreen(
          mapBuilder: (spots, onTap) => Center(
            child: Wrap(
              children: [
                for (final spot in spots)
                  TextButton(
                    onPressed: () => onTap(spot),
                    child: Text('스팟 ${spot.id}'),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pumpAndSettle();
}

void main() {
  test(
    'family routes follow the selected period, including yesterday without a walk today',
    () async {
      final now = DateTime.now();
      final yesterday = DateTime(
        now.year,
        now.month,
        now.day,
      ).subtract(const Duration(hours: 1));
      final repository = _Repository();
      final container = ProviderContainer(
        overrides: [
          walkRepositoryProvider.overrideWithValue(repository),
          walkHistoryProvider.overrideWith(
            (ref) async => [
              for (final (id, date, status) in [
                (1, yesterday, 'COMPLETED'),
                (2, yesterday.subtract(const Duration(hours: 1)), 'COMPLETED'),
                (3, now.subtract(const Duration(days: 4)), 'COMPLETED'),
                (4, yesterday, 'ACTIVE'),
              ])
                WalkSession.fromJson({
                  'id': id,
                  'startedAt': date.toIso8601String(),
                  'status': status,
                }),
            ],
          ),
        ],
      );
      addTearDown(container.dispose);
      final today = container.listen(
        familyMapWalkDetailsProvider(1),
        (_, _) {},
      );
      addTearDown(today.close);
      expect(
        await container.read(familyMapWalkDetailsProvider(1).future),
        isEmpty,
      );
      final recent = container.listen(
        familyMapWalkDetailsProvider(3),
        (_, _) {},
      );
      addTearDown(recent.close);
      final details = await container.read(
        familyMapWalkDetailsProvider(3).future,
      );
      expect(details.map((detail) => detail.id), [1, 2]);
      expect(repository.walkDetailsRequested, [1, 2]);
      expect(details.every((detail) => detail.routeGeoJson != null), isTrue);
    },
  );

  test('map response contains only our dogs count', () {
    final parsed = MarkingSpotMapItem.fromJson({
      'id': 11,
      'lat': 37.3,
      'lng': 127,
      'familyDogCount': 1,
    });
    expect(parsed.familyDogCount, 1);
  });

  testWidgets(
    'shows real marking places and opens both dogs records without loading other routes',
    (tester) async {
      final repository = _Repository();
      await _open(tester, repository);
      expect(find.text('우리 강아지 마킹 스팟 2곳'), findsOneWidget);
      expect(find.text('스팟 13'), findsNothing);
      expect(find.text('A강아지'), findsNothing);
      expect(find.text('B강아지'), findsNothing);
      expect(find.text('우리 가족 1마리 · 다른 강아지 1마리'), findsNothing);
      expect(find.text('우리 강아지 마킹 스팟 · 발바닥'), findsOneWidget);
      expect(repository.routeRequests, 0);
      expect(repository.daysRequested, [1]);
      await tester.tap(find.text('스팟 11'));
      await tester.pumpAndSettle();
      expect(repository.detailRequested, 11);
      expect(find.text('A강아지'), findsOneWidget);
      expect(find.text('B강아지'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'filters confirmed marking dates and ignores an older pending response',
    (tester) async {
      final repository = _Repository()
        ..pendingToday = Completer<List<MarkingSpotMapItem>>();
      await _open(tester, repository);
      await tester.tap(find.text('최근 3일'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.textContaining('최근 3일 우리 강아지가 마킹한 장소예요'), findsOneWidget);
      repository.pendingToday!.complete([]);
      await tester.pumpAndSettle();
      expect(find.text('우리 강아지 마킹 스팟 2곳'), findsOneWidget);
      expect(repository.daysRequested, [1, 3]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'shows loading failures and retries without inventing zero traces',
    (tester) async {
      final repository = _Repository()..failNext = true;
      await _open(tester, repository, scale: 1.4);
      expect(find.text('마킹 스팟을 불러오지 못했어요'), findsOneWidget);
      expect(find.text('아직 우리 강아지 마킹 스팟이 없어요'), findsNothing);
      await tester.tap(find.text('다시 불러오기'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.text('우리 강아지 마킹 스팟 2곳'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
