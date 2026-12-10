import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../auth/domain/providers/legal_provider.dart';
import '../../../auth/presentation/screens/terms_acceptance_screen.dart';
import '../../../../core/notifications/fcm_service.dart';
import '../../../../core/notifications/in_app_banner.dart';
import '../../../community/presentation/screens/community_tab.dart';
import '../../../profile/presentation/screens/profile_tab.dart';
import '../../../walk/domain/providers/walk_provider.dart';
import 'home_tab.dart';
import '../../domain/providers/home_provider.dart';
import 'neighborhood_setup_screen.dart';
import 'walk_place_tab.dart';
import '../widgets/app_intro_gate.dart';

final _currentTabIndexProvider = StateProvider<int>((ref) => 0);

class MainScreen extends ConsumerStatefulWidget {
  const MainScreen({super.key});

  static void jumpToTab(BuildContext context, int index) {
    ProviderScope.containerOf(
      context,
    ).read(_currentTabIndexProvider.notifier).state = index;
  }

  @override
  ConsumerState<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends ConsumerState<MainScreen> {
  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(userProfileProvider);
    if (profile.isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (profile.hasError) {
      return Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () => ref.invalidate(userProfileProvider),
            child: const Text('프로필 다시 불러오기'),
          ),
        ),
      );
    }
    final consent = ref.watch(legalConsentStatusProvider);
    if (consent.isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (consent.hasError) {
      return Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () => ref.invalidate(legalConsentStatusProvider),
            child: const Text('약관 동의 상태 다시 불러오기'),
          ),
        ),
      );
    }
    if (consent.value != true) return const TermsAcceptanceScreen();
    if (!profile.value!.hasNeighborhood) {
      return NeighborhoodSetupScreen(profile: profile.value!);
    }
    final currentIndex = ref.watch(_currentTabIndexProvider);
    return AppIntroGate(
      key: ValueKey(profile.value!.id),
      userId: profile.value!.id,
      onReady: () => ref.read(fcmServiceProvider).initialize(),
      child: Scaffold(
        body: Stack(
          children: [
            IndexedStack(
              index: currentIndex,
              children: [
                const HomeTab(),
                WalkPlaceTab(active: currentIndex == 1),
                const CommunityTab(),
                const ProfileTab(),
              ],
            ),
            const BannerLayer(),
          ],
        ),
        bottomNavigationBar: BottomNavigationBar(
          currentIndex: currentIndex,
          onTap: (index) {
            if (index == 0) {
              ref.invalidate(walkHistoryProvider);
              ref.invalidate(todayWalkStatsProvider);
              ref.invalidate(todayDogCaloriesProvider);
              ref.invalidate(todayMeetsProvider);
            }
            ref.read(_currentTabIndexProvider.notifier).state = index;
          },
          type: BottomNavigationBarType.fixed,
          selectedItemColor: const Color(0xFF4CAF50),
          unselectedItemColor: Colors.grey,
          items: const [
            BottomNavigationBarItem(icon: Icon(Icons.home), label: '홈'),
            BottomNavigationBarItem(
              icon: Icon(Icons.map_outlined),
              label: '지도',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.people_outline),
              label: '커뮤니티',
            ),
            BottomNavigationBarItem(icon: Icon(Icons.person), label: '프로필'),
          ],
        ),
      ),
    );
  }
}
