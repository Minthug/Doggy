import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/painting.dart';
import '../../../walk/data/local/walk_draft_store.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/oauth_login_attempt.dart';
import '../../data/models/legal_documents.dart';
import 'legal_provider.dart';
import '../../../dog/domain/providers/dog_provider.dart';
import '../../../household/domain/providers/household_provider.dart';
import '../../../walk/domain/providers/walk_provider.dart';
import '../../../walk/domain/providers/monthly_medal_provider.dart';
import '../../../walk/domain/providers/walk_active_provider.dart';
import '../../../home/domain/providers/home_provider.dart';
import '../../../../main.dart' show navigatorKey;
import '../../../../core/notifications/fcm_service.dart';

// 로그인 상태
final isLoggedInProvider = FutureProvider<bool>((ref) async {
  final repo = ref.watch(authRepositoryProvider);
  // 토큰 있으면 로그인된 것으로 판단
  return await repo.hasToken();
});

// 로그인/회원가입 액션
final authActionProvider = Provider<AuthAction>((ref) {
  return AuthAction(ref);
});

class AuthAction {
  final Ref _ref;
  Future<void>? _logoutInFlight;

  AuthAction(this._ref);

  Future<void> login(String email, String password) async {
    final repo = _ref.read(authRepositoryProvider);
    final tokens = await repo.login(email: email, password: password);
    await repo.saveTokens(tokens);
    await OAuthLoginAttempt.clear();
    _invalidateDataProviders();
    _ref.invalidate(isLoggedInProvider);
  }

  Future<void> signUp(
    String email,
    String password,
    String nickname, {
    required LegalConsent consent,
    String? phone,
    String? address,
    String? birthDate,
  }) async {
    final repo = _ref.read(authRepositoryProvider);
    final tokens = await repo.signUp(
      email: email,
      password: password,
      nickname: nickname,
      consent: consent,
      phone: phone,
      address: address,
      birthDate: birthDate,
    );
    await repo.saveTokens(tokens);
    await OAuthLoginAttempt.clear();
    _invalidateDataProviders();
    _ref.invalidate(isLoggedInProvider);
  }

  Future<void> logout() => _logoutInFlight ??= _performLogout();

  Future<void> deleteAccount(String password) async {
    final repo = _ref.read(authRepositoryProvider);
    final draftKey = await _ref.read(walkDraftUserKeyProvider.future);
    await repo.deleteAccount(password);
    try {
      try {
        // 서버의 계정·토큰 연결은 이미 삭제됐다. SDK 실패로 로컬 로그아웃을 막지 않는다.
        await _ref.read(fcmServiceProvider).revokeLocalToken();
      } catch (_) {}
      _ref.invalidate(walkActiveProvider);
      await Future.wait([
        OAuthLoginAttempt.clear(),
        if (draftKey != null)
          _ref
              .read(walkDraftStoreProvider.future)
              .then((store) => store.remove(draftKey)),
      ]);
    } finally {
      try {
        await repo.clearLocalSession();
      } finally {
        PaintingBinding.instance.imageCache
          ..clear()
          ..clearLiveImages();
        navigatorKey.currentState?.pushNamedAndRemoveUntil(
          '/login',
          (_) => false,
        );
        _invalidateDataProviders();
        _ref.invalidate(isLoggedInProvider);
      }
    }
  }

  Future<void> _performLogout() async {
    final repo = _ref.read(authRepositoryProvider);
    try {
      try {
        await OAuthLoginAttempt.clear();
      } catch (_) {}
      try {
        await _ref.read(fcmServiceProvider).unregisterToken();
      } catch (_) {
        // 서버 연결 실패 시에도 일반 로그아웃과 로컬 토큰 삭제는 진행한다.
      }
      await repo.logout();
    } finally {
      navigatorKey.currentState?.pushNamedAndRemoveUntil(
        '/login',
        (_) => false,
      );
      _invalidateDataProviders();
      _ref.invalidate(isLoggedInProvider);
      _logoutInFlight = null;
    }
  }

  void _invalidateDataProviders() {
    _ref.invalidate(walkDraftUserKeyProvider);
    _ref.invalidate(legalConsentStatusProvider);
    _ref.invalidate(userProfileProvider);
    _ref.invalidate(myDogsProvider);
    _ref.invalidate(myHouseholdProvider);
    _ref.invalidate(todayWalkStatsProvider);
    _ref.invalidate(walkIndexProvider);
    _ref.invalidate(walkHistoryProvider);
    _ref.invalidate(walkActiveProvider);
    _ref.invalidate(monthlyWalkStatsProvider);
    _ref.invalidate(monthlyMedalProgressProvider);
    _ref.invalidate(monthlyMedalsProvider);
    _ref.invalidate(walkMilestonesProvider);
  }
}
