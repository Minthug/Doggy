import 'package:geolocator/geolocator.dart';

/// 근접 알림용 위치는 경로의 이동 거리 필터와 독립적으로 갱신한다.
class WalkProximityReporter {
  final Future<void> Function(int sessionId, double lat, double lng) send;
  final DateTime Function() now;
  int? _sessionId;
  int? _inFlightSession;
  DateTime? _lastAttempt;
  Position? _lastPosition;

  WalkProximityReporter({required this.send, DateTime Function()? now})
    : now = now ?? DateTime.now;

  Future<void> report(int sessionId, Position position) async {
    if (_sessionId != sessionId) {
      _sessionId = sessionId;
      _lastAttempt = null;
      _lastPosition = null;
    }
    final currentTime = now();
    final age = currentTime.difference(position.timestamp);
    if (age.isNegative ||
        age > const Duration(seconds: 10) ||
        !position.accuracy.isFinite ||
        position.accuracy < 0 ||
        position.accuracy > 40 ||
        !position.latitude.isFinite ||
        position.latitude.abs() > 90 ||
        !position.longitude.isFinite ||
        position.longitude.abs() > 180) {
      return;
    }
    final previous = _lastPosition;
    if (previous != null) {
      final seconds =
          position.timestamp.difference(previous.timestamp).inMilliseconds /
          1000;
      if (seconds <= 0 ||
          Geolocator.distanceBetween(
                    previous.latitude,
                    previous.longitude,
                    position.latitude,
                    position.longitude,
                  ) /
                  seconds >
              12) {
        return;
      }
    }
    if (_inFlightSession == sessionId ||
        _lastAttempt != null &&
            currentTime.difference(_lastAttempt!) < const Duration(seconds: 10)) {
      return;
    }
    _lastAttempt = currentTime;
    _lastPosition = position;
    _inFlightSession = sessionId;
    try {
      await send(sessionId, position.latitude, position.longitude);
    } finally {
      if (_inFlightSession == sessionId) _inFlightSession = null;
    }
  }
}
