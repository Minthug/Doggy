import 'package:dio/dio.dart';
import 'dart:io';
import '../../../../core/notifications/ping_alert.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/api/api_client.dart';
import '../models/walk_model.dart';
import '../models/monthly_walk_medal.dart';
import '../models/walk_milestone.dart';

String _formatDateTime(DateTime dt) {
  final local = dt.toLocal();
  return '${local.year.toString().padLeft(4, '0')}'
      '-${local.month.toString().padLeft(2, '0')}'
      '-${local.day.toString().padLeft(2, '0')}'
      'T${local.hour.toString().padLeft(2, '0')}'
      ':${local.minute.toString().padLeft(2, '0')}'
      ':${local.second.toString().padLeft(2, '0')}';
}

final walkRepositoryProvider = Provider<WalkRepository>((ref) {
  return WalkRepository(ref.watch(dioProvider));
});

class WalkRepository {
  final Dio _dio;

  WalkRepository(this._dio);

  Future<List<WalkMilestone>> checkWalkMilestones() async {
    final response = await _dio.post('/api/walks/medals/milestones/check');
    return (response.data as List)
        .map((item) => WalkMilestone.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<MonthlyMedalProgress> checkMonthlyMedal() async {
    final response = await _dio.post('/api/walks/medals/check');
    return MonthlyMedalProgress.fromJson(response.data as Map<String, dynamic>);
  }

  Future<List<MonthlyWalkMedal>> getMonthlyMedals() async {
    final response = await _dio.get('/api/walks/medals');
    return (response.data as List)
        .map((item) => MonthlyWalkMedal.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<WalkSession> start({List<int> dogIds = const []}) async {
    final response = await _dio.post(
      '/api/walks',
      data: dogIds.isEmpty ? null : {'dogIds': dogIds},
    );
    return WalkSession.fromJson(response.data);
  }

  Future<WalkSession> pause(int sessionId) async {
    final response = await _dio.patch('/api/walks/$sessionId/pause');
    return WalkSession.fromJson(response.data);
  }

  Future<WalkSession> resume(int sessionId) async {
    final response = await _dio.patch('/api/walks/$sessionId/resume');
    return WalkSession.fromJson(response.data);
  }

  Future<WalkDetail> complete({
    required int sessionId,
    required List<Map<String, dynamic>> points,
    required DateTime endedAt,
  }) async {
    final response = await _dio.post(
      '/api/walks/$sessionId/complete',
      data: {'endedAt': _formatDateTime(endedAt), 'points': points},
      options: Options(receiveTimeout: const Duration(seconds: 30)),
    );
    return WalkDetail.fromJson(response.data);
  }

  Future<List<MarkingSpotCandidate>> getMarkingCandidates(int sessionId) async {
    final response = await _dio.get('/api/walks/$sessionId/marking-candidates');
    return (response.data as List)
        .map(
          (item) => MarkingSpotCandidate.fromJson(item as Map<String, dynamic>),
        )
        .toList();
  }

  Future<void> submitMarkingFeedback({
    required int sessionId,
    required Map<String, bool> answers,
    required List<int> dogIds,
  }) async {
    await _dio.post(
      '/api/walks/$sessionId/marking-feedback',
      data: {
        'answers': answers.entries
            .map((entry) => {'candidateKey': entry.key, 'marked': entry.value})
            .toList(),
        'dogIds': dogIds,
      },
    );
  }

  Future<void> submitManualMarkingFeedback({
    required int sessionId,
    required double lat,
    required double lng,
    required List<int> dogIds,
  }) async {
    await _dio.post(
      '/api/walks/$sessionId/marking-feedback/manual',
      data: {'lat': lat, 'lng': lng, 'dogIds': dogIds},
    );
  }

  Future<MarkingSpot> shareMarkingSpot({
    required int sessionId,
    required MarkingSpotCandidate candidate,
    required List<int> dogIds,
  }) async {
    final response = await _dio.post(
      '/api/walks/$sessionId/marking-spots',
      data: {
        'lat': candidate.lat,
        'lng': candidate.lng,
        'detectedAt': candidate.detectedAt,
        'dogIds': dogIds,
      },
    );
    return MarkingSpot.fromJson(response.data);
  }

  Future<PopularMarkingSpot?> getPopularMarkingSpot(
    double lat,
    double lng,
  ) async {
    final response = await _dio.get(
      '/api/walks/marking-spots/popular',
      queryParameters: {'lat': lat, 'lng': lng},
    );
    if (response.statusCode == 204 || response.data == null) return null;
    return PopularMarkingSpot.fromJson(response.data as Map<String, dynamic>);
  }

  Future<List<MarkingSpotMapItem>> getNearbyMarkingSpots(
    double lat,
    double lng, {
    required int days,
  }) async {
    final response = await _dio.get(
      '/api/walks/marking-spots/nearby',
      queryParameters: {'lat': lat, 'lng': lng, 'days': days},
    );
    return (response.data as List)
        .map(
          (item) => MarkingSpotMapItem.fromJson(item as Map<String, dynamic>),
        )
        .toList();
  }

  Future<List<WalkSession>> getHistory({int page = 0, int size = 20}) async {
    final response = await _dio.get(
      '/api/walks',
      queryParameters: {'page': page, 'size': size},
    );
    return (response.data as List).map((e) => WalkSession.fromJson(e)).toList();
  }

  Future<List<MarkingSpotMapItem>> getMapMarkingSpots({
    required double south,
    required double west,
    required double north,
    required double east,
    required int days,
    required MarkingSpotMapScope scope,
  }) async {
    final response = await _dio.get(
      '/api/walks/marking-spots/map',
      queryParameters: {
        'south': south,
        'west': west,
        'north': north,
        'east': east,
        'days': days,
        'scope': scope.name.toUpperCase(),
      },
    );
    return (response.data as List)
        .map(
          (item) => MarkingSpotMapItem.fromJson(item as Map<String, dynamic>),
        )
        .toList();
  }

  Future<TodayWalkStats> getTodayStats() async {
    final response = await _dio.get('/api/walks/stats/today');
    return TodayWalkStats.fromJson(response.data as Map<String, dynamic>);
  }

  Future<MonthlyWalkStats> getMonthlyStats(int year, int month) async {
    final response = await _dio.get(
      '/api/walks/stats/monthly',
      queryParameters: {'year': year, 'month': month},
    );
    return MonthlyWalkStats.fromJson(
      response.data as Map<String, dynamic>,
      month: month,
    );
  }

  Future<WalkDetail> archive(int sessionId) async {
    final response = await _dio.patch('/api/walks/$sessionId/archive');
    return WalkDetail.fromJson(response.data as Map<String, dynamic>);
  }

  Future<WalkDetail> unarchive(int sessionId) async {
    final response = await _dio.delete('/api/walks/$sessionId/archive');
    return WalkDetail.fromJson(response.data as Map<String, dynamic>);
  }

  Future<WalkDetail> getDetail(int sessionId) async {
    final response = await _dio.get('/api/walks/$sessionId');
    return WalkDetail.fromJson(response.data);
  }

  Future<MarkingSpotDetail> getMarkingSpotDetail(int spotId) async {
    final response = await _dio.get('/api/walks/marking-spots/$spotId');
    return MarkingSpotDetail.fromJson(response.data);
  }

  Future<void> publish(int sessionId, String title) async {
    await _dio.patch(
      '/api/walks/$sessionId/publish',
      data: {'title': title, 'routeDisclosureAccepted': true},
    );
  }

  Future<void> unpublish(int sessionId) async {
    await _dio.patch('/api/walks/$sessionId/unpublish');
  }

  Future<List<PublicRoute>> getPublicRoutes({
    int page = 0,
    int size = 20,
    double? lat,
    double? lng,
  }) async {
    final queryParameters = <String, dynamic>{'page': page, 'size': size};
    if (lat != null) {
      queryParameters['lat'] = lat;
    }
    if (lng != null) {
      queryParameters['lng'] = lng;
    }

    final response = await _dio.get(
      '/api/walks/public',
      queryParameters: queryParameters,
    );
    return (response.data as List).map((e) => PublicRoute.fromJson(e)).toList();
  }

  Future<void> toggleLike(int sessionId) async {
    await _dio.post('/api/walks/$sessionId/like');
  }

  Future<void> toggleBookmark(int sessionId) async {
    await _dio.post('/api/walks/$sessionId/bookmark');
  }

  Future<List<PingAlert>> updateLocation(
    int sessionId,
    double lat,
    double lng, {
    double? accuracyMeters,
    DateTime? recordedAt,
  }) async {
    final response = await _dio.patch(
      '/api/walks/$sessionId/location',
      data: {
        'lat': lat,
        'lng': lng,
        'alertDeliveryVersion': Platform.isAndroid ? 2 : 0,
        'accuracyMeters': ?accuracyMeters,
        if (recordedAt != null)
          'recordedAt': recordedAt.toUtc().toIso8601String(),
      },
    );
    final data = response.data;
    if (data is! Map || data['alerts'] is! List) return [];
    return (data['alerts'] as List)
        .map(
          (item) => PingAlert.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList();
  }

  Future<List<WalkMeet>> getMeets(int sessionId) async {
    final response = await _dio.get('/api/walks/$sessionId/meets');
    return (response.data as List).map((e) => WalkMeet.fromJson(e)).toList();
  }

  Future<List<WalkTraceDiscovery>> getTraceDiscoveries(int sessionId) async {
    final response = await _dio.get('/api/walks/$sessionId/traces');
    return (response.data as List)
        .map((e) => WalkTraceDiscovery.fromJson(e))
        .toList();
  }
}
