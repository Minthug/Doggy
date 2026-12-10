import 'package:doggy/features/walk/presentation/widgets/walk_route_overlays.dart';
import 'package:flutter/material.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';
import 'package:flutter_test/flutter_test.dart';

class _Camera implements NaverMapController {
  final updates = <NCameraUpdate>[];
  @override
  Future<bool> updateCamera(NCameraUpdate update) async {
    updates.add(update);
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('경로 전체와 지도 카드의 여백을 카메라에 반영한다', () async {
    final controller = _Camera();
    const points = [
      NLatLng(37.2, 126.9),
      NLatLng(37.21, 126.91),
      NLatLng(37.2, 126.9),
    ];
    const padding = EdgeInsets.fromLTRB(36, 224, 36, 230);
    await showWalkRouteOverview(controller, points, padding: padding);
    final payload = controller.updates.single.toNPayload().map;
    expect(payload['bounds'], {
      'southWest': {'lat': 37.2, 'lng': 126.9},
      'northEast': {'lat': 37.21, 'lng': 126.91},
    });
    expect(payload['boundsPadding'], {
      'left': 36.0,
      'top': 224.0,
      'right': 36.0,
      'bottom': 230.0,
    });
  });

  test('경로가 없으면 이동하지 않고 한 지점만 있으면 해당 지점을 보여준다', () async {
    final controller = _Camera();
    await showWalkRouteOverview(controller, []);
    expect(controller.updates, isEmpty);
    const point = NLatLng(37.2, 126.9);
    await showWalkRouteOverview(controller, [point, point]);
    final payload = controller.updates.single.toNPayload().map;
    expect(payload['target'], {'lat': 37.2, 'lng': 126.9});
    expect(payload['zoom'], 17);
  });
}
