import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../data/models/monthly_walk_medal.dart';
import '../../data/models/walk_milestone.dart';
import 'pixelfx_season_effect.dart';
import 'pixel_walk_medal.dart';

class WalkMedalArt extends StatelessWidget {
  final int year;
  final int month;
  final double size;
  final bool earned;
  final bool interactive;

  const WalkMedalArt({
    super.key,
    required this.year,
    required this.month,
    this.size = 156,
    this.earned = true,
    this.interactive = false,
  });

  @override
  Widget build(BuildContext context) {
    final season = month == 12 || month <= 2
        ? (
            name: '겨울',
            ink: const Color(0xFF255B9B),
            fill: const Color(0xFFD6E8FF),
            rim: const Color(0xFF5B8BC8),
          )
        : month <= 5
        ? (
            name: '봄',
            ink: const Color(0xFFA93265),
            fill: const Color(0xFFFCE0EC),
            rim: const Color(0xFFD45A8B),
          )
        : month <= 8
        ? (
            name: '여름',
            ink: const Color(0xFF126958),
            fill: const Color(0xFFC9F1E8),
            rim: const Color(0xFF269A83),
          )
        : (
            name: '가을',
            ink: const Color(0xFF9B4A16),
            fill: const Color(0xFFFFE0BF),
            rim: const Color(0xFFD78532),
          );
    final ink = earned ? season.ink : const Color(0xFF9E9E9E);
    final rim = earned ? season.rim : const Color(0xFFBDBDBD);
    final medal = Semantics(
      label:
          '$year년 $month월 ${season.name} 산책 메달${earned ? '' : ', 아직 획득하지 않음'}',
      image: true,
      child: ExcludeSemantics(
        child: PixelWalkMedal(
          year: year,
          month: month,
          size: size,
          ink: ink,
          fill: earned ? season.fill : const Color(0xFFF3F3F3),
          rim: rim,
        ),
      ),
    );
    return interactive
        ? _RotatingMedal(
            label: '$year년 $month월 ${season.name} 산책 메달',
            month: month,
            child: ExcludeSemantics(child: medal),
          )
        : medal;
  }
}

class WalkMilestoneMedalArt extends StatelessWidget {
  final WalkMilestone medal;
  final double size;
  final bool interactive;
  const WalkMilestoneMedalArt({
    super.key,
    required this.medal,
    this.size = 112,
    this.interactive = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = switch (medal.kind) {
      WalkMilestoneKind.firstWalk => (
        const Color(0xFF95621A),
        const Color(0xFFFFEDB9),
        const Color(0xFFD6A144),
      ),
      WalkMilestoneKind.walks10 => (
        const Color(0xFF654399),
        const Color(0xFFECDDFB),
        const Color(0xFFAA7DCB),
      ),
      WalkMilestoneKind.distance10km => (
        const Color(0xFF176E65),
        const Color(0xFFCEEEE7),
        const Color(0xFF3B9A8B),
      ),
    };
    final label = '${medal.title} 메달, ${medal.earned ? '획득' : '아직 획득하지 않음'}';
    final art = PixelWalkMedal(
      year: medal.earnedAt?.year ?? DateTime.now().year,
      month: 1,
      size: size,
      milestoneCode: medal.code,
      ink: medal.earned ? colors.$1 : const Color(0xFF9E9E9E),
      fill: medal.earned ? colors.$2 : const Color(0xFFF3F3F3),
      rim: medal.earned ? colors.$3 : const Color(0xFFBDBDBD),
    );
    return interactive
        ? _RotatingMedal(label: label, month: null, child: art)
        : Semantics(label: label, image: true, child: art);
  }
}

class _RotatingMedal extends StatefulWidget {
  final String label;
  final int? month;
  final Widget child;
  const _RotatingMedal({
    required this.label,
    required this.month,
    required this.child,
  });

  @override
  State<_RotatingMedal> createState() => _RotatingMedalState();
}

class _RotatingMedalState extends State<_RotatingMedal>
    with TickerProviderStateMixin {
  late final _rotation = AnimationController.unbounded(vsync: this);
  late final _weather = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2000),
  );
  static const _turn = math.pi * 2;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!MediaQuery.disableAnimationsOf(context) && widget.month != null) {
      precacheImage(AssetImage(pixelFxSeasonAsset(widget.month!)), context);
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      _rotation.stop();
      _rotation.value = 0;
      _weather.reset();
    }
  }

  @override
  void dispose() {
    _rotation.dispose();
    _weather.dispose();
    super.dispose();
  }

  void _spin() {
    if (MediaQuery.disableAnimationsOf(context)) return;
    if (widget.month != null) _weather.forward(from: 0);
    _rotation.animateTo(
      ((_rotation.value / _turn).floor() + 1) * _turn,
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
    );
  }

  void _settle() {
    final target = (_rotation.value / _turn).round() * _turn;
    if (MediaQuery.disableAnimationsOf(context)) {
      _rotation.value = target;
    } else {
      _rotation.animateTo(
        target,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.label,
    button: true,
    hint: widget.month == null
        ? '두 번 탭하면 회전합니다. 좌우로 밀어서 돌려볼 수도 있어요.'
        : '두 번 탭하면 회전하며 계절 효과가 흩날립니다. 좌우로 밀어서 돌려볼 수도 있어요.',
    onTap: _spin,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: _spin,
      onHorizontalDragStart: (_) {
        _rotation.stop();
        if (!MediaQuery.disableAnimationsOf(context) && widget.month != null) {
          _weather.forward(from: 0);
        }
      },
      onHorizontalDragUpdate: (details) {
        _rotation.value += details.delta.dx / context.size!.width * math.pi;
      },
      onHorizontalDragEnd: (_) => _settle(),
      onHorizontalDragCancel: _settle,
      child: AnimatedBuilder(
        animation: Listenable.merge([_rotation, _weather]),
        child: widget.child,
        builder: (context, child) => Stack(
          clipBehavior: Clip.none,
          children: [
            Transform(
              key: const ValueKey('monthly-medal-rotation'),
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0018)
                ..rotateY(_rotation.value),
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.rotationY(
                  math.cos(_rotation.value) < 0 ? math.pi : 0,
                ),
                child: child,
              ),
            ),
            if (_weather.isAnimating && widget.month != null)
              Positioned.fill(
                child: IgnorePointer(
                  child: PixelFxSeasonEffect(
                    key: const ValueKey('monthly-medal-season-effect'),
                    month: widget.month!,
                    progress: _weather.value,
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

Future<bool?> showMonthlyWalkMedal(
  BuildContext context,
  MonthlyWalkMedal medal, {
  bool showCollectionAction = true,
  bool preview = false,
}) => showDialog<bool>(
  context: context,
  builder: (context) => AlertDialog(
    backgroundColor: Colors.white,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    title: Text(preview ? '메달 지급 예시' : '함께 해냈어요!', textAlign: TextAlign.center),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          WalkMedalArt(year: medal.year, month: medal.month, interactive: true),
          const SizedBox(height: 8),
          const Text(
            '터치하거나 밀면 계절 효과와 함께 돌아가요',
            style: TextStyle(fontSize: 11, color: Color(0xFF607164)),
          ),
          const SizedBox(height: 20),
          Text(
            '${medal.dogName}와 나의 ${medal.month}월',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            '함께 걸은 시간이\n또 하나의 추억이 됐어요.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFF607164)),
          ),
          const SizedBox(height: 16),
          Text(
            '${medal.earnedAt.year}.${medal.earnedAt.month.toString().padLeft(2, '0')}.${medal.earnedAt.day.toString().padLeft(2, '0')} 획득',
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
          Text(
            '${(medal.targetMeters / 1000).toStringAsFixed(1)}km 목표 달성',
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('닫기'),
      ),
      if (showCollectionAction)
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('메달함 보기'),
        ),
    ],
  ),
);
