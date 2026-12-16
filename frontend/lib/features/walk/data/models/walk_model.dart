int _nonNegativeInt(dynamic value) {
  final parsed = value is num ? value.toInt() : 0;
  return parsed < 0 ? 0 : parsed;
}

class WalkSessionDog {
  final int id;
  final String name;
  final String? breed;
  final String? profileImage;

  const WalkSessionDog({
    required this.id,
    required this.name,
    this.breed,
    this.profileImage,
  });

  factory WalkSessionDog.fromJson(Map<String, dynamic> json) => WalkSessionDog(
    id: json['id'],
    name: json['name'] ?? '',
    breed: json['breed'],
    profileImage: json['profileImage'],
  );
}

class WalkSession {
  final int id;
  final String? startedAt;
  final String? endedAt;
  final int distanceMeters;
  final int durationSeconds;
  final String status;
  final bool archived;
  final String? detailsExpireAt;
  final bool detailsPurged;
  final List<WalkSessionDog> dogs;

  WalkSession({
    required this.id,
    this.startedAt,
    this.endedAt,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.status,
    this.archived = false,
    this.detailsExpireAt,
    this.detailsPurged = false,
    this.dogs = const [],
  });

  factory WalkSession.fromJson(Map<String, dynamic> json) => WalkSession(
    id: json['id'],
    startedAt: json['startedAt'],
    endedAt: json['endedAt'],
    distanceMeters: _nonNegativeInt(json['distanceMeters']),
    durationSeconds: _nonNegativeInt(json['durationSeconds']),
    status: json['status'] ?? '',
    archived: json['archived'] ?? false,
    detailsExpireAt: json['detailsExpireAt'],
    detailsPurged: json['detailsPurged'] ?? false,
    dogs:
        (json['dogs'] as List<dynamic>?)
            ?.map((e) => WalkSessionDog.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [],
  );

  String get distanceText {
    if (distanceMeters >= 1000) {
      return '${(distanceMeters / 1000).toStringAsFixed(2)}km';
    }
    return '${distanceMeters}m';
  }

  String get durationText {
    final m = durationSeconds ~/ 60;
    final s = durationSeconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  DateTime? get startedAtDate =>
      startedAt != null ? DateTime.parse(startedAt!) : null;
}

class WalkDetail {
  final int id;
  final int? ownerId;
  final String? startedAt;
  final String? endedAt;
  final int distanceMeters;
  final int durationSeconds;
  final String status;
  final String? routeGeoJson;
  final bool archived;
  final String? tracePathData;
  final String? detailsExpireAt;
  final bool detailsPurged;
  final List<WalkSessionDog> dogs;
  final List<MarkingSpotCandidate> markingSpotCandidates;
  final List<MarkingSpot> markingSpots;

  WalkDetail({
    required this.id,
    this.ownerId,
    this.startedAt,
    this.endedAt,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.status,
    this.routeGeoJson,
    this.archived = false,
    this.tracePathData,
    this.detailsExpireAt,
    this.detailsPurged = false,
    this.dogs = const [],
    this.markingSpotCandidates = const [],
    this.markingSpots = const [],
  });

  factory WalkDetail.fromJson(Map<String, dynamic> json) => WalkDetail(
    id: json['id'],
    ownerId: json['ownerId'] as int?,
    startedAt: json['startedAt'],
    endedAt: json['endedAt'],
    distanceMeters: _nonNegativeInt(json['distanceMeters']),
    durationSeconds: _nonNegativeInt(json['durationSeconds']),
    status: json['status'] ?? '',
    routeGeoJson: json['routeGeoJson'],
    archived: json['archived'] ?? false,
    tracePathData: json['tracePathData'],
    detailsExpireAt: json['detailsExpireAt'],
    detailsPurged: json['detailsPurged'] ?? false,
    dogs:
        (json['dogs'] as List<dynamic>?)
            ?.map((e) => WalkSessionDog.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [],
    markingSpotCandidates:
        (json['markingSpotCandidates'] as List<dynamic>?)
            ?.map(
              (e) => MarkingSpotCandidate.fromJson(e as Map<String, dynamic>),
            )
            .toList() ??
        [],
    markingSpots:
        (json['markingSpots'] as List<dynamic>?)
            ?.map((e) => MarkingSpot.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [],
  );

  String get distanceText {
    if (distanceMeters >= 1000) {
      return '${(distanceMeters / 1000).toStringAsFixed(2)}km';
    }
    return '${distanceMeters}m';
  }

  String get durationText {
    final m = durationSeconds ~/ 60;
    final s = durationSeconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }
}

class MarkingSpotCandidate {
  final String candidateKey;
  final double lat;
  final double lng;
  final String? detectedAt;
  final int dwellSeconds;
  final int nearbyVisitCount;

  const MarkingSpotCandidate({
    required this.candidateKey,
    required this.lat,
    required this.lng,
    this.detectedAt,
    required this.dwellSeconds,
    required this.nearbyVisitCount,
  });

  factory MarkingSpotCandidate.fromJson(Map<String, dynamic> json) {
    return MarkingSpotCandidate(
      candidateKey: json['candidateKey'] ?? '',
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
      detectedAt: json['detectedAt'],
      dwellSeconds: json['dwellSeconds'] ?? 0,
      nearbyVisitCount: json['nearbyVisitCount'] ?? 0,
    );
  }

  String get dwellText {
    if (dwellSeconds >= 60) {
      return '${dwellSeconds ~/ 60}분 ${dwellSeconds % 60}초';
    }
    return '$dwellSeconds초';
  }

  String get timeText {
    final time = DateTime.tryParse(detectedAt ?? '');
    if (time == null) return '시간 미상';
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }
}

class MarkingSpot {
  final int id;
  final double lat;
  final double lng;
  final int visitCount;
  final String? lastVisitedAt;

  const MarkingSpot({
    required this.id,
    required this.lat,
    required this.lng,
    required this.visitCount,
    this.lastVisitedAt,
  });

  factory MarkingSpot.fromJson(Map<String, dynamic> json) {
    return MarkingSpot(
      id: json['id'],
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
      visitCount: json['visitCount'] ?? 0,
      lastVisitedAt: json['lastVisitedAt'],
    );
  }
}

enum MarkingSpotMapScope {
  family('우리 강아지'),
  others('다른 강아지'),
  all('전체');

  final String label;
  const MarkingSpotMapScope(this.label);
  bool includes(MarkingSpotMapItem spot) => switch (this) {
    family => spot.familyDogCount > 0,
    others => spot.otherDogCount > 0,
    all => spot.familyDogCount + spot.otherDogCount > 0,
  };
}

class MarkingSpotMapItem {
  final int id;
  final double lat;
  final double lng;
  final int familyDogCount;
  final int otherDogCount;
  final String? lastVisitedAt;
  final String? lastRainAt;

  const MarkingSpotMapItem({
    required this.id,
    required this.lat,
    required this.lng,
    required this.familyDogCount,
    this.otherDogCount = 0,
    this.lastVisitedAt,
    this.lastRainAt,
  });

  factory MarkingSpotMapItem.fromJson(Map<String, dynamic> json) =>
      MarkingSpotMapItem(
        id: json['id'] as int,
        lat: (json['lat'] as num).toDouble(),
        lng: (json['lng'] as num).toDouble(),
        familyDogCount: (json['familyDogCount'] as num).toInt(),
        otherDogCount: (json['otherDogCount'] as num?)?.toInt() ?? 0,
        lastVisitedAt: json['lastVisitedAt'] as String?,
        lastRainAt: json['lastRainAt'] as String?,
      );
}

class PopularMarkingSpot {
  final int id;
  final double lat;
  final double lng;
  final int dogCount;
  final bool familyVisited;
  final String? lastVisitedAt;
  final String? lastRainAt;

  const PopularMarkingSpot({
    required this.id,
    required this.lat,
    required this.lng,
    required this.dogCount,
    this.familyVisited = false,
    this.lastVisitedAt,
    this.lastRainAt,
  });

  factory PopularMarkingSpot.fromJson(Map<String, dynamic> json) =>
      PopularMarkingSpot(
        id: json['id'] as int,
        lat: (json['lat'] as num).toDouble(),
        lng: (json['lng'] as num).toDouble(),
        dogCount: (json['dogCount'] as num).toInt(),
        familyVisited: json['familyVisited'] == true,
        lastVisitedAt: json['lastVisitedAt'],
        lastRainAt: json['lastRainAt'],
      );
}

class MarkingSpotDetail {
  final int id;
  final double lat;
  final double lng;
  final int visitCount;
  final String? lastVisitedAt;
  final String? lastRainAt;
  final List<MarkingSpotVisit> visits;

  const MarkingSpotDetail({
    required this.id,
    required this.lat,
    required this.lng,
    required this.visitCount,
    this.lastVisitedAt,
    this.lastRainAt,
    this.visits = const [],
  });

  factory MarkingSpotDetail.fromJson(Map<String, dynamic> json) {
    return MarkingSpotDetail(
      id: json['id'],
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
      visitCount: json['visitCount'] ?? 0,
      lastVisitedAt: json['lastVisitedAt'],
      lastRainAt: json['lastRainAt'],
      visits:
          (json['visits'] as List<dynamic>?)
              ?.map((e) => MarkingSpotVisit.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }
}

class MarkingSpotVisit {
  final int id;
  final bool familyDog;
  final String? visitedAt;
  final MarkingSpotVisitDog dog;

  const MarkingSpotVisit({
    required this.id,
    this.familyDog = false,
    this.visitedAt,
    required this.dog,
  });

  factory MarkingSpotVisit.fromJson(Map<String, dynamic> json) {
    return MarkingSpotVisit(
      id: json['id'],
      familyDog: json['familyDog'] == true,
      visitedAt: json['visitedAt'],
      dog: MarkingSpotVisitDog.fromJson(json['dog'] as Map<String, dynamic>),
    );
  }
}

class MarkingSpotVisitDog {
  final int id;
  final String name;
  final String? breed;
  final String? profileImage;

  const MarkingSpotVisitDog({
    required this.id,
    required this.name,
    this.breed,
    this.profileImage,
  });

  factory MarkingSpotVisitDog.fromJson(Map<String, dynamic> json) {
    return MarkingSpotVisitDog(
      id: json['id'],
      name: json['name'] ?? '이름 없는 강아지',
      breed: json['breed'],
      profileImage: json['profileImage'],
    );
  }
}

class PublicRoute {
  final int sessionId;
  final String title;
  final String dogName;
  final int distanceMeters;
  final int durationSeconds;
  final String? startedAt;
  final int likeCount;
  final bool likedByMe;
  final bool bookmarkedByMe;
  final String? routeGeoJson;

  PublicRoute({
    required this.sessionId,
    required this.title,
    required this.dogName,
    required this.distanceMeters,
    required this.durationSeconds,
    this.startedAt,
    required this.likeCount,
    required this.likedByMe,
    required this.bookmarkedByMe,
    this.routeGeoJson,
  });

  factory PublicRoute.fromJson(Map<String, dynamic> json) => PublicRoute(
    sessionId: json['sessionId'],
    title: json['title'] ?? '',
    dogName: json['dogName'] ?? '댕댕이',
    distanceMeters: json['distanceMeters'] ?? 0,
    durationSeconds: json['durationSeconds'] ?? 0,
    startedAt: json['startedAt'],
    likeCount: json['likeCount'] ?? 0,
    likedByMe: json['likedByMe'] ?? false,
    bookmarkedByMe: json['bookmarkedByMe'] ?? false,
    routeGeoJson: json['routeGeoJson'],
  );

  String get distanceText {
    if (distanceMeters >= 1000) {
      return '${(distanceMeters / 1000).toStringAsFixed(1)}km';
    }
    return '${distanceMeters}m';
  }

  String get durationText {
    final m = durationSeconds ~/ 60;
    return '$m분';
  }
}

class TodayWalkMeets {
  final List<WalkMeet> meets;
  final int failedSessionCount;
  const TodayWalkMeets({this.meets = const [], this.failedSessionCount = 0});

  List<WalkMeetDog> get dogs {
    final recent = meets.indexed.toList()
      ..sort((a, b) {
        final aTime =
            DateTime.tryParse(a.$2.metAt)?.millisecondsSinceEpoch ?? 0;
        final bTime =
            DateTime.tryParse(b.$2.metAt)?.millisecondsSinceEpoch ?? 0;
        final order = bTime.compareTo(aTime);
        return order == 0 ? a.$1.compareTo(b.$1) : order;
      });
    final unique = <int, WalkMeetDog>{};
    for (final (_, meet) in recent) {
      for (final dog in meet.dogs) {
        unique.putIfAbsent(dog.id, () => dog);
      }
    }
    return unique.values.toList(growable: false);
  }
}

class WalkMeet {
  final String metAt;
  final WalkMeetUser user;
  final List<WalkMeetDog> dogs;

  WalkMeet({required this.metAt, required this.user, required this.dogs});

  factory WalkMeet.fromJson(Map<String, dynamic> json) => WalkMeet(
    metAt: json['metAt'] ?? '',
    user: WalkMeetUser.fromJson(json['user']),
    dogs: (json['dogs'] as List? ?? [])
        .map((d) => WalkMeetDog.fromJson(d))
        .toList(),
  );
}

class WalkMeetUser {
  final int id;
  final String nickname;
  final String? profileImage;

  WalkMeetUser({required this.id, required this.nickname, this.profileImage});

  factory WalkMeetUser.fromJson(Map<String, dynamic> json) => WalkMeetUser(
    id: json['id'],
    nickname: json['nickname'] ?? '',
    profileImage: json['profileImage'],
  );
}

class WalkMeetDog {
  final int id;
  final String name;
  final String? breed;
  final String? profileImage;
  final List<String> warnings;
  final bool isFavorited;

  WalkMeetDog({
    required this.id,
    required this.name,
    this.breed,
    this.profileImage,
    required this.warnings,
    this.isFavorited = false,
  });

  factory WalkMeetDog.fromJson(Map<String, dynamic> json) => WalkMeetDog(
    id: json['id'],
    name: json['name'] ?? '',
    breed: json['breed'],
    profileImage: json['profileImage'],
    warnings: (json['warnings'] as List? ?? [])
        .map((w) => w.toString())
        .toList(),
    isFavorited: json['isFavorited'] ?? false,
  );
}

class WalkTraceDiscovery {
  final int sessionId;
  final String recency;
  final String routeGeoJson;
  final List<WalkTraceDog> dogs;

  WalkTraceDiscovery({
    required this.sessionId,
    required this.recency,
    required this.routeGeoJson,
    required this.dogs,
  });

  factory WalkTraceDiscovery.fromJson(Map<String, dynamic> json) =>
      WalkTraceDiscovery(
        sessionId: json['sessionId'],
        recency: json['recency'] ?? 'WITHIN_THREE_DAYS',
        routeGeoJson: json['routeGeoJson'] ?? '',
        dogs: (json['dogs'] as List? ?? [])
            .map((dog) => WalkTraceDog.fromJson(dog))
            .toList(),
      );

  bool get isToday => recency == 'TODAY';

  String get recencyText => isToday ? '오늘 이 길을 지났어요' : '최근 3일 안에 다녀갔어요';
}

class WalkTraceDog {
  final int id;
  final String name;
  final String? breed;
  final String? profileImage;

  WalkTraceDog({
    required this.id,
    required this.name,
    this.breed,
    this.profileImage,
  });

  factory WalkTraceDog.fromJson(Map<String, dynamic> json) => WalkTraceDog(
    id: json['id'],
    name: json['name'] ?? '',
    breed: json['breed'],
    profileImage: json['profileImage'],
  );
}

class MonthlyWalkStats {
  final int totalDistanceMeters;
  final int totalDurationSeconds;
  final int walkCount;
  final int month;

  MonthlyWalkStats({
    required this.totalDistanceMeters,
    required this.totalDurationSeconds,
    required this.walkCount,
    required this.month,
  });

  factory MonthlyWalkStats.fromJson(
    Map<String, dynamic> json, {
    required int month,
  }) {
    return MonthlyWalkStats(
      totalDistanceMeters: (json['totalDistanceMeters'] as num?)?.toInt() ?? 0,
      totalDurationSeconds:
          (json['totalDurationSeconds'] as num?)?.toInt() ?? 0,
      walkCount: (json['walkCount'] as num?)?.toInt() ?? 0,
      month: month,
    );
  }

  String get distanceText {
    if (totalDistanceMeters >= 1000) {
      return '${(totalDistanceMeters / 1000).toStringAsFixed(1)}km';
    }
    return '${totalDistanceMeters}m';
  }

  String get durationText {
    final minutes = totalDurationSeconds ~/ 60;
    if (minutes >= 60) {
      return '${minutes ~/ 60}시간 ${minutes % 60}분';
    }
    return '$minutes분';
  }
}

class TodayWalkStats {
  final int totalDistanceMeters;
  final int totalDurationSeconds;
  final int walkCount;

  TodayWalkStats({
    required this.totalDistanceMeters,
    required this.totalDurationSeconds,
    required this.walkCount,
  });

  factory TodayWalkStats.fromJson(Map<String, dynamic> json) {
    return TodayWalkStats(
      totalDistanceMeters: (json['totalDistanceMeters'] as num?)?.toInt() ?? 0,
      totalDurationSeconds:
          (json['totalDurationSeconds'] as num?)?.toInt() ?? 0,
      walkCount: (json['walkCount'] as num?)?.toInt() ?? 0,
    );
  }

  String get distanceText {
    if (totalDistanceMeters >= 1000) {
      return '${(totalDistanceMeters / 1000).toStringAsFixed(1)}km';
    }
    return '${totalDistanceMeters}m';
  }

  String get durationText {
    final minutes = totalDurationSeconds ~/ 60;
    return '$minutes분';
  }
}
