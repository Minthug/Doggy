class MonthlyWalkMedal {
  final int id;
  final int year;
  final int month;
  final String dogName;
  final int targetMeters;
  final int distanceMeters;
  final DateTime earnedAt;

  const MonthlyWalkMedal({
    required this.id,
    required this.year,
    required this.month,
    required this.dogName,
    required this.targetMeters,
    required this.distanceMeters,
    required this.earnedAt,
  });

  factory MonthlyWalkMedal.fromJson(Map<String, dynamic> json) =>
      MonthlyWalkMedal(
        id: (json['id'] as num).toInt(),
        year: (json['year'] as num).toInt(),
        month: (json['month'] as num).toInt(),
        dogName: json['dogName'] as String,
        targetMeters: (json['targetMeters'] as num).toInt(),
        distanceMeters: (json['distanceMeters'] as num).toInt(),
        earnedAt: DateTime.parse(json['earnedAt'] as String),
      );
}

class MonthlyMedalProgress {
  final int year;
  final int month;
  final String? dogName;
  final int targetMeters;
  final int distanceMeters;
  final MonthlyWalkMedal? medal;

  const MonthlyMedalProgress({
    required this.year,
    required this.month,
    required this.dogName,
    required this.targetMeters,
    required this.distanceMeters,
    this.medal,
  });

  bool get hasGoal => targetMeters > 0;
  double get progress =>
      hasGoal ? (distanceMeters / targetMeters).clamp(0.0, 1.0) : 0;

  factory MonthlyMedalProgress.fromJson(Map<String, dynamic> json) =>
      MonthlyMedalProgress(
        year: (json['year'] as num).toInt(),
        month: (json['month'] as num).toInt(),
        dogName: json['dogName'] as String?,
        targetMeters: (json['targetMeters'] as num).toInt(),
        distanceMeters: (json['distanceMeters'] as num).toInt(),
        medal: json['medal'] == null
            ? null
            : MonthlyWalkMedal.fromJson(json['medal'] as Map<String, dynamic>),
      );
}
