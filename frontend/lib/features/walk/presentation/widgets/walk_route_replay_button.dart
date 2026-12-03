import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';
import 'package:geolocator/geolocator.dart';

import 'walk_route_overlays.dart';

class WalkRouteReplayButton extends StatefulWidget {
  final List<NPathOverlay> paths;
  final Future<void> Function() onPrepare;
  final NMarker walker;
  final List<NMarker> spots;
  final List<NMarker> footprints;

  const WalkRouteReplayButton({
    super.key,
    required this.paths,
    required this.onPrepare,
    required this.walker,
    this.spots = const [],
    this.footprints = const [],
  });

  @override
  State<WalkRouteReplayButton> createState() => WalkRouteReplayButtonState();
}

class WalkRouteReplayButtonState extends State<WalkRouteReplayButton>
    with SingleTickerProviderStateMixin {
  late final _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 7200),
  )..addListener(_draw);
  List<double> _lengths = [];
  final _samples = <({NLatLng point, double distance})>[];
  List<double> _arrivals = [];
  List<int> _footstepIndices = [];
  int _lastFrameMs = -100;
  bool _preparing = false;
  bool _playing = false;
  bool _played = false;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _animation.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _hideFootprints();
        setState(() {
          _playing = false;
          _finished = true;
        });
      }
    });
  }

  void _draw() {
    final elapsed = _animation.value * 7.2;
    final frameMs = (elapsed * 1000).round();
    if (_animation.value != 0 &&
        _animation.value != 1 &&
        frameMs - _lastFrameMs < 33) {
      return;
    }
    _lastFrameMs = frameMs;
    final progress = (elapsed / 6).clamp(0.0, 1.0);
    final total = _lengths.fold(0.0, (sum, length) => sum + length);
    var remaining = total * progress;
    for (var index = 0; index < widget.paths.length; index++) {
      final length = _lengths[index];
      widget.paths[index].setProgress(
        length == 0 ? 1 : (remaining / length).clamp(0.0, 1.0),
      );
      remaining -= length;
    }
    final distance = total * progress;
    final current = _pointAt(distance);
    widget.walker.setPosition(current.point);
    widget.walker.setAngle(current.angle);
    widget.walker.setAnchor(
      NPoint(.5 + math.sin(elapsed * math.pi / .18) * .15, .5),
    );
    widget.walker.setIsVisible(elapsed < 6);
    // 8개 핀을 재사용하고, 지나간 발자국은 1.2초 동안 사라지게 한다.
    final lastStep = (math.min(elapsed, 6) / .18).floor();
    for (var index = 0; index < widget.footprints.length; index++) {
      final step = lastStep - (lastStep - index) % widget.footprints.length;
      final age = elapsed - step * .18;
      final footprint = widget.footprints[index];
      final visible = step >= 0 && age < 1.2;
      if (visible) {
        if (_footstepIndices[index] != step) {
          final at = _pointAt(total * (step * .18 / 6));
          footprint.setPosition(at.point);
          footprint.setAngle((at.angle + (step.isEven ? -10 : 10) + 360) % 360);
          footprint.setAnchor(NPoint(step.isEven ? .2 : .8, .5));
          _footstepIndices[index] = step;
        }
        footprint.setAlpha(
          math.pow((1 - age / 1.2).clamp(0.0, 1.0), 2).toDouble(),
        );
      }
      if (footprint.isVisible != visible) footprint.setIsVisible(visible);
    }
    for (var index = 0; index < widget.spots.length; index++) {
      final visible = distance >= _arrivals[index];
      if (widget.spots[index].isVisible != visible) {
        widget.spots[index].setIsVisible(visible);
      }
    }
  }

  ({NLatLng point, double angle}) _pointAt(double distance) {
    for (var index = 1; index < _samples.length; index++) {
      final next = _samples[index];
      if (next.distance < distance) continue;
      final previous = _samples[index - 1];
      final length = next.distance - previous.distance;
      if (length == 0) continue;
      final fraction = ((distance - previous.distance) / length).clamp(
        0.0,
        1.0,
      );
      final dx =
          (next.point.longitude - previous.point.longitude) *
          math.cos(previous.point.latitude * math.pi / 180);
      final dy = next.point.latitude - previous.point.latitude;
      return (
        point: NLatLng(
          previous.point.latitude +
              (next.point.latitude - previous.point.latitude) * fraction,
          previous.point.longitude +
              (next.point.longitude - previous.point.longitude) * fraction,
        ),
        angle: (math.atan2(dx, dy) * 180 / math.pi + 360) % 360,
      );
    }
    return (point: _samples.last.point, angle: 0);
  }

  void _hideFootprints() {
    widget.walker.setIsVisible(false);
    for (final footprint in widget.footprints) {
      footprint.setIsVisible(false);
    }
  }

  void stop() {
    _animation.stop();
    for (final path in widget.paths) {
      path.setProgress(1);
    }
    _hideFootprints();
    for (final spot in widget.spots) {
      spot.setIsVisible(true);
    }
    setState(() {
      _preparing = false;
      _playing = false;
      _finished = false;
    });
  }

  Future<void> _play() async {
    setState(() => _preparing = true);
    try {
      await widget.onPrepare();
      if (!mounted || !_preparing) return;
      _samples.clear();
      _lastFrameMs = -100;
      _footstepIndices = List.filled(widget.footprints.length, -1);
      var distance = 0.0;
      _lengths = [];
      for (final path in widget.paths) {
        final start = distance;
        final points = path.coords;
        _samples.add((point: points.first, distance: distance));
        for (var index = 1; index < points.length; index++) {
          distance += _distance(points[index - 1], points[index]);
          _samples.add((point: points[index], distance: distance));
        }
        _lengths.add(distance - start);
      }
      _arrivals = [
        for (final spot in widget.spots)
          _samples
              .reduce(
                (a, b) =>
                    _distance(a.point, spot.position) <=
                        _distance(b.point, spot.position)
                    ? a
                    : b,
              )
              .distance,
      ];
      widget.walker.setPosition(_samples.first.point);
      widget.walker.setIsVisible(true);
      setState(() {
        _preparing = false;
        _playing = true;
        _played = true;
        _finished = false;
      });
      _animation.forward(from: 0);
      if (MediaQuery.disableAnimationsOf(context)) _animation.value = 1;
    } catch (_) {
      if (mounted) stop();
    }
  }

  double _distance(NLatLng a, NLatLng b) => Geolocator.distanceBetween(
    a.latitude,
    a.longitude,
    b.latitude,
    b.longitude,
  );

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      FilledButton.tonalIcon(
        onPressed: widget.paths.isEmpty
            ? null
            : (_playing || _preparing ? stop : _play),
        icon: Icon(
          _playing || _preparing ? Icons.stop : Icons.play_arrow,
          size: 18,
        ),
        label: Text(
          _preparing
              ? '준비 중…'
              : _playing
              ? '재생 중지'
              : _played
              ? '다시 재생'
              : '산책 다시보기',
        ),
        style: FilledButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: walkRouteAccent,
        ),
      ),
      if (_playing || _finished)
        Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * .52,
          ),
          margin: const EdgeInsets.only(top: 4),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            _finished ? '오늘도 함께 잘 걸었어요 🐾' : '함께 걸었던 길을 따라가요 🐾',
            style: const TextStyle(fontSize: 11, color: walkRouteAccent),
          ),
        ),
    ],
  );
}
