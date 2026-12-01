import 'package:flutter/material.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';
import 'package:geolocator/geolocator.dart';

const walkRouteColor = Color(0xFF4CAF50);
const walkRouteAccent = Color(0xFF2E7D32);

Future<List<NLatLng>> addWalkRouteOverlays({
  required BuildContext context,
  required NaverMapController controller,
  required List<List<NLatLng>> segments,
  required String idPrefix,
}) async {
  final points = segments.expand((segment) => segment).toList();
  if (points.isEmpty) return points;
  for (final (index, segment) in segments.indexed) {
    await controller.addOverlay(
      NPathOverlay(
        id: '$idPrefix-route-$index',
        coords: segment,
        color: walkRouteColor,
        width: 6,
        outlineColor: Colors.white,
        outlineWidth: 2,
      ),
    );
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
            padding: const EdgeInsets.fromLTRB(48, 88, 48, 48),
          )
        : NCameraUpdate.scrollAndZoomTo(target: first, zoom: 17),
  );
}
