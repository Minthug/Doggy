import 'dart:async';
import 'package:doggy/features/walk/domain/walk_proximity_reporter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:dio/dio.dart';
import 'package:doggy/features/walk/data/repositories/walk_repository.dart';

void main() {
  var clock = DateTime(2026, 12, 16, 12);
  Position fix({DateTime? at, double lat = 37, double accuracy = 5}) =>
      Position(
        latitude: lat,
        longitude: 127,
        timestamp: at ?? clock,
        accuracy: accuracy,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0,
      );
  setUp(() => clock = DateTime(2026, 12, 16, 12));

  test('GPS 정확도와 측정 시각을 UTC로 서버에 전달한다', () async {
    Map<String, dynamic>? sent;
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            sent = request.data as Map<String, dynamic>;
            handler.resolve(
              Response(
                requestOptions: request,
                statusCode: 200,
                data: {'alerts': []},
              ),
            );
          },
        ),
      );
    final repository = WalkRepository(dio);
    final reporter = WalkProximityReporter(
      now: () => clock,
      send: (id, position) async {
        await repository.updateLocation(
          id,
          position.latitude,
          position.longitude,
          accuracyMeters: position.accuracy,
          recordedAt: position.timestamp,
        );
      },
    );
    final position = fix(accuracy: 7);
    await reporter.report(1, position);
    expect(sent?['accuracyMeters'], 7);
    expect(sent?['recordedAt'], position.timestamp.toUtc().toIso8601String());
    expect(sent?['lat'], position.latitude);
  });

  test('움직이지 않아도 새 GPS로 10초마다 위치를 갱신한다', () async {
    final calls = <int>[];
    final reporter = WalkProximityReporter(
      now: () => clock,
      send: (id, position) async => calls.add(id),
    );
    for (var i = 0; i < 15; i++) {
      await reporter.report(1, fix());
      clock = clock.add(const Duration(seconds: 5));
    }
    expect(calls, hasLength(8));
  });

  test('오래된 위치·낮은 정확도·GPS 점프는 근접 판정으로 보내지 않는다', () async {
    var calls = 0;
    final reporter = WalkProximityReporter(
      now: () => clock,
      send: (id, position) async {
        calls++;
      },
    );
    await reporter.report(
      1,
      fix(at: clock.subtract(const Duration(seconds: 11))),
    );
    await reporter.report(1, fix(accuracy: 60));
    await reporter.report(1, fix(at: clock.add(const Duration(seconds: 1))));
    expect(calls, 0);
    await reporter.report(1, fix());
    clock = clock.add(const Duration(seconds: 10));
    await reporter.report(1, fix(lat: 38));
    expect(calls, 1);
    await reporter.report(1, fix());
    expect(calls, 2);
  });

  test('응답 지연 중 요청을 겹치지 않고 실패 후 다시 갱신한다', () async {
    final waiting = Completer<void>();
    var calls = 0;
    final reporter = WalkProximityReporter(
      now: () => clock,
      send: (id, position) {
        calls++;
        return calls == 1 ? waiting.future : Future.value();
      },
    );
    final first = reporter.report(1, fix());
    final failed = expectLater(first, throwsStateError);
    clock = clock.add(const Duration(seconds: 10));
    await reporter.report(1, fix());
    expect(calls, 1);
    waiting.completeError(StateError('offline'));
    await failed;
    await reporter.report(1, fix());
    expect(calls, 2);
    await reporter.report(2, fix());
    expect(calls, 3);
  });
}
