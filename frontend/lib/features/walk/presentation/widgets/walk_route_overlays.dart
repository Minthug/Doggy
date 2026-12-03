import 'package:flutter/material.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';
import 'package:geolocator/geolocator.dart';

const walkRouteColor = Color(0xFF4CAF50);
const walkRouteAccent = Color(0xFF2E7D32);

NMarker createWalkReplayWalker({
  String id = 'walk-replay-paw',
  Size size = const Size(32, 32),
}) =>
    NMarker(
        id: id,
        position: const NLatLng(0, 0),
        icon: const NOverlayImage.fromAssetImage(
          'assets/markers/route/replay-paw.png',
        ),
        size: size,
        anchor: const NPoint(.5, .5),
        isForceShowIcon: true,
        isHideCollidedMarkers: false,
      )
      ..setIsVisible(false)
      ..setZIndex(100);

List<NMarker> createWalkReplayFootprints() => [
  for (var index = 0; index < 8; index++)
    createWalkReplayWalker(
      id: 'walk-replay-footprint-$index',
      size: const Size(22, 22),
    )..setZIndex(99),
];

Future<List<NLatLng>> addWalkRouteOverlays({
  required BuildContext context,
  required NaverMapController controller,
  required List<List<NLatLng>> segments,
  required String idPrefix,
  required List<NPathOverlay> paths,
  required NMarker walker,
  required List<NMarker> footprints,
}) async {
  final points = segments.expand((segment) => segment).toList();
  if (points.isEmpty) return points;
  for (final (index, segment) in segments.indexed) {
    final path = NPathOverlay(
      id: '$idPrefix-route-$index',
      coords: segment,
      color: const Color(0xFFC8DEBF),
      width: 6,
      outlineColor: Colors.white,
      outlineWidth: 2,
      passedColor: walkRouteColor,
      passedOutlineColor: Colors.white,
      progress: 1,
    );
    await controller.addOverlay(path);
    paths.add(path);
  }
  if (!context.mounted) return points;
  await controller.addOverlay(walker);
  for (final footprint in footprints) {
    if (!context.mounted) return points;
    await controller.addOverlay(footprint);
  }
  final first = points.first;
  final last = points.last;
  final isLoop =
      Geolocator.distanceBetween(
        first.latitude,
        first.longitude,
        last.latitude,
        last.longitude,
      ) <
      20;
  final endpoints = isLoop
      ? [(first, 'loop')]
      : [(first, 'start'), (last, 'end')];
  for (final (index, endpoint) in endpoints.indexed) {
    if (!context.mounted) return points;
    final (position, label) = endpoint;
    final size = Size(isLoop ? 76 : 48, 28);
    // 임시 캐시가 지워져도 핀이 유지되도록 앱 에셋을 사용한다.
    final icon = NOverlayImage.fromAssetImage(
      'assets/markers/route/$label.png',
    );
    if (!context.mounted) return points;
    await controller.addOverlay(
      NMarker(
        id: '$idPrefix-endpoint-$index',
        position: position,
        icon: icon,
        size: size,
        anchor: const NPoint(0.5, 0.5),
        isForceShowIcon: true,
        isHideCollidedMarkers: false,
      ),
    );
  }
  return points;
}

Future<void> showWalkRouteOverview(
  NaverMapController controller,
  List<NLatLng> points,
) async {
  if (points.isEmpty) return;
  final first = points.first;
  final hasExtent = points.any(
    (point) =>
        point.latitude != first.latitude || point.longitude != first.longitude,
  );
  await controller.updateCamera(
    hasExtent
        ? NCameraUpdate.fitBounds(
            NLatLngBounds.from(points),
            padding: const EdgeInsets.fromLTRB(48, 88, 48, 76),
          )
        : NCameraUpdate.scrollAndZoomTo(target: first, zoom: 17),
  );
}
