enum WalkMilestoneKind { firstWalk, walks10, distance10km }

class WalkMilestone {
  final WalkMilestoneKind kind;
  final int current;
  final DateTime? earnedAt;
  const WalkMilestone({
    required this.kind,
    required this.current,
    this.earnedAt,
  });

  String get code => switch (kind) {
    WalkMilestoneKind.firstWalk => 'FIRST_WALK',
    WalkMilestoneKind.walks10 => 'WALKS_10',
    WalkMilestoneKind.distance10km => 'DISTANCE_10KM',
  };
  String get title => switch (kind) {
    WalkMilestoneKind.firstWalk => '첫 산책',
    WalkMilestoneKind.walks10 => '산책 10회',
    WalkMilestoneKind.distance10km => '누적 10km',
  };
  String get condition => switch (kind) {
    WalkMilestoneKind.firstWalk => '첫 산책을 완료하면 받을 수 있어요.',
    WalkMilestoneKind.walks10 => '산책을 10회 완료하면 받을 수 있어요.',
    WalkMilestoneKind.distance10km => '완료한 산책 거리가 10km가 되면 받을 수 있어요.',
  };
  int get target => switch (kind) {
    WalkMilestoneKind.firstWalk => 1,
    WalkMilestoneKind.walks10 => 10,
    WalkMilestoneKind.distance10km => 10000,
  };
  bool get earned => earnedAt != null;
  double get progress => (current / target).clamp(0.0, 1.0);
  String get progressText => kind == WalkMilestoneKind.distance10km
      ? '${((current / 100).floor() / 10).toStringAsFixed(1)} / 10km'
      : '${current.clamp(0, target)} / $target회';

  factory WalkMilestone.fromJson(Map<String, dynamic> json) => WalkMilestone(
    kind: switch (json['code']) {
      'FIRST_WALK' => WalkMilestoneKind.firstWalk,
      'WALKS_10' => WalkMilestoneKind.walks10,
      'DISTANCE_10KM' => WalkMilestoneKind.distance10km,
      _ => throw FormatException('알 수 없는 시작 메달: ${json['code']}'),
    },
    current: (json['current'] as num).toInt(),
    earnedAt: json['earnedAt'] == null
        ? null
        : DateTime.parse(json['earnedAt'] as String),
  );
}
