import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/api/api_client.dart';
import '../models/household_model.dart';

final householdRepositoryProvider = Provider<HouseholdRepository>((ref) {
  return HouseholdRepository(ref.watch(dioProvider));
});

class HouseholdRepository {
  final Dio _dio;

  HouseholdRepository(this._dio);

  Future<Household> create(String name) async {
    final response = await _dio.post('/api/households', data: {'name': name});
    return Household.fromJson(response.data);
  }

  Future<Household> getMyHousehold() async {
    final response = await _dio.get('/api/households/me');
    return Household.fromJson(response.data);
  }

  Future<HouseholdJoinStatus> join(String inviteCode) async {
    final response = await _dio.post(
      '/api/households/join',
      data: {'inviteCode': inviteCode},
    );
    return HouseholdJoinStatus.fromJson(response.data);
  }

  Future<String> refreshInviteCode() async {
    final response = await _dio.post('/api/households/invite-code/refresh');
    return response.data['inviteCode'] as String;
  }

  Future<Household> transferOwner(int targetUserId) async {
    final response = await _dio.post(
      '/api/households/owner/transfer',
      data: {'targetUserId': targetUserId},
    );
    return Household.fromJson(response.data);
  }

  Future<HouseholdJoinStatus?> getJoinRequest() async {
    final response = await _dio.get('/api/households/join-request');
    return response.statusCode == 204 || response.data == null
        ? null
        : HouseholdJoinStatus.fromJson(response.data);
  }

  Future<void> cancelJoinRequest() async =>
      _dio.delete('/api/households/join-request');

  Future<void> approveJoinRequest(int id) async =>
      _dio.post('/api/households/join-requests/$id/approve');

  Future<void> rejectJoinRequest(int id) async =>
      _dio.post('/api/households/join-requests/$id/reject');

  Future<void> removeMember(int userId) async =>
      _dio.delete('/api/households/members/$userId');

  Future<void> leave() async {
    await _dio.delete('/api/households/leave');
  }
}
