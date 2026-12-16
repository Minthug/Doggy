import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../auth/domain/providers/auth_provider.dart';
import '../../../household/presentation/screens/household_screen.dart';
import 'push_setting_screen.dart';
import 'account_deletion_screen.dart';
import '../../../dog/data/models/dog_model.dart';
import '../../../dog/domain/providers/dog_provider.dart';
import '../../../dog/presentation/screens/dog_detail_screen.dart';
import '../../../dog/presentation/screens/dog_register_screen.dart';
import '../../../home/domain/providers/home_provider.dart';
import '../../../walk/data/models/walk_model.dart';
import '../../../walk/domain/providers/walk_provider.dart';
import 'profile_settings_screen.dart';
import '../../../home/presentation/screens/neighborhood_setup_screen.dart';
import '../../../home/data/models/user_profile_model.dart';
import '../../../walk/presentation/widgets/dog_face_icon.dart';
import '../../../walk/presentation/screens/monthly_medals_screen.dart';

// base64 또는 URL 이미지를 ImageProvider로 변환
ImageProvider? _dogImageProvider(String? profileImage) {
  if (profileImage == null) return null;
  if (profileImage.startsWith('data:image')) {
    return MemoryImage(base64Decode(profileImage.split(',').last));
  }
  return NetworkImage(profileImage);
}

class ProfileTab extends ConsumerWidget {
  const ProfileTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(userProfileProvider);
    final dogsAsync = ref.watch(myDogsProvider);
    final statsAsync = ref.watch(monthlyWalkStatsProvider);

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text('프로필', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            // 프로필 헤더
            profileAsync.when(
              data: (profile) => _ProfileHeader(
                nickname: profile.nickname,
                profileImage: profile.profileImage,
                nicknameChanged: profile.nicknameChanged,
              ),
              loading: () =>
                  const _ProfileHeader(nickname: '...', profileImage: null),
              error: (_, _) =>
                  const _ProfileHeader(nickname: '사용자', profileImage: null),
            ),

            const SizedBox(height: 12),

            profileAsync.when(
              data: (profile) => _HomeAddressCard(profile: profile),
              loading: () => const _LoadingCard(height: 100),
              error: (_, _) => TextButton(
                onPressed: () => ref.invalidate(userProfileProvider),
                child: const Text('내 정보 다시 불러오기'),
              ),
            ),
            const SizedBox(height: 12),

            // 내 반려견
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    '내 반려견',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  TextButton.icon(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const DogRegisterScreen(),
                      ),
                    ),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('반려견 등록'),
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFF4CAF50),
                    ),
                  ),
                ],
              ),
            ),

            dogsAsync.when(
              data: (dogs) => dogs.isEmpty
                  ? _EmptyDogs(
                      onAdd: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const DogRegisterScreen(),
                        ),
                      ),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: dogs.length,
                      itemBuilder: (context, index) =>
                          _DogCard(dog: dogs[index]),
                    ),
              loading: () => const _LoadingCard(height: 100),
              error: (_, _) => TextButton(
                onPressed: () => ref.invalidate(myDogsProvider),
                child: const Text('반려견 목록 다시 불러오기'),
              ),
            ),

            const SizedBox(height: 12),

            // 이번 달 산책 통계
            statsAsync.when(
              data: (stats) => _MonthlyStatsCard(stats: stats),
              loading: () => const _LoadingCard(height: 130),
              error: (_, _) => const SizedBox.shrink(),
            ),

            const SizedBox(height: 12),

            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Card(
                color: Colors.white,
                elevation: 0,
                child: ListTile(
                  leading: const Icon(
                    Icons.workspace_premium_outlined,
                    color: Color(0xFF9B6B1C),
                  ),
                  title: const Text('산책 메달함'),
                  subtitle: const Text('반려견과 함께 채운 한 달의 기록'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const MonthlyMedalsScreen(),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // 가족 관리
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: GestureDetector(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const HouseholdScreen()),
                ),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 8,
                      ),
                    ],
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.people_outlined, color: Color(0xFF4CAF50)),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text('가족 관리', style: TextStyle(fontSize: 15)),
                      ),
                      Icon(Icons.chevron_right, color: Colors.grey),
                    ],
                  ),
                ),
              ),
            ),

            const SizedBox(height: 12),

            // 알림 설정
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: GestureDetector(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const PushSettingScreen()),
                ),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 8,
                      ),
                    ],
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.notifications_outlined,
                        color: Color(0xFF4CAF50),
                      ),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text('알림 설정', style: TextStyle(fontSize: 15)),
                      ),
                      Icon(Icons.chevron_right, color: Colors.grey),
                    ],
                  ),
                ),
              ),
            ),

            const SizedBox(height: 24),

            // 로그아웃
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('로그아웃'),
                        content: const Text('로그아웃 하시겠습니까?'),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('취소'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text(
                              '로그아웃',
                              style: TextStyle(color: Colors.red),
                            ),
                          ),
                        ],
                      ),
                    );
                    if (confirmed == true && context.mounted) {
                      await ref.read(authActionProvider).logout();
                      if (context.mounted) {
                        Navigator.of(
                          context,
                        ).pushNamedAndRemoveUntil('/login', (_) => false);
                      }
                    }
                  },
                  icon: const Icon(Icons.logout, color: Colors.red),
                  label: const Text(
                    '로그아웃',
                    style: TextStyle(color: Colors.red),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Colors.red),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
            ),

            TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const AccountDeletionScreen(),
                ),
              ),
              child: const Text('회원 탈퇴', style: TextStyle(color: Colors.grey)),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }
}

class _HomeAddressCard extends StatelessWidget {
  final UserProfile profile;
  const _HomeAddressCard({required this.profile});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Card(
      margin: EdgeInsets.zero,
      color: Colors.white,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: const Icon(Icons.home_outlined, color: Color(0xFF4CAF50)),
        title: const Text(
          '집주소 · 내 동네',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            profile.hasNeighborhood
                ? '${profile.address}\n집 주변 2km를 내 동네로 사용해요'
                : '집주소를 등록하고 내 동네의 마킹 스팟을 찾아보세요',
          ),
        ),
        trailing: Text(
          profile.hasNeighborhood ? '변경' : '등록',
          style: const TextStyle(color: Color(0xFF4CAF50)),
        ),
        isThreeLine: true,
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => NeighborhoodSetupScreen(
              profile: profile,
              returnAfterSave: true,
            ),
          ),
        ),
      ),
    ),
  );
}

class _ProfileHeader extends StatelessWidget {
  final String nickname;
  final String? profileImage;
  final bool nicknameChanged;

  const _ProfileHeader({
    required this.nickname,
    required this.profileImage,
    this.nicknameChanged = false,
  });

  ImageProvider? _imageProvider() {
    if (profileImage == null) return null;
    if (profileImage!.startsWith('data:image')) {
      return MemoryImage(base64Decode(profileImage!.split(',').last));
    }
    return NetworkImage(profileImage!);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
      child: Column(
        children: [
          GestureDetector(
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ProfileSettingsScreen(
                  initialNickname: nickname,
                  initialProfileImage: profileImage,
                  nicknameChanged: nicknameChanged,
                ),
              ),
            ),
            behavior: HitTestBehavior.opaque,
            child: Stack(
              alignment: Alignment.bottomRight,
              children: [
                CircleAvatar(
                  radius: 40,
                  backgroundColor: const Color(0xFFE8F5E9),
                  backgroundImage: _imageProvider(),
                  child: profileImage == null
                      ? const Icon(
                          Icons.person,
                          size: 40,
                          color: Color(0xFF4CAF50),
                        )
                      : null,
                ),
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: const BoxDecoration(
                    color: Color(0xFF4CAF50),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.edit, size: 13, color: Colors.white),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            nickname,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          TextButton.icon(
            icon: const Icon(Icons.edit_outlined, size: 16),
            label: const Text('프로필 수정'),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ProfileSettingsScreen(
                  initialNickname: nickname,
                  initialProfileImage: profileImage,
                  nicknameChanged: nicknameChanged,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MonthlyStatsCard extends StatelessWidget {
  final MonthlyWalkStats stats;

  const _MonthlyStatsCard({required this.stats});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 8,
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${stats.month}월 산책 기록',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _StatItem(
                  icon: Icons.directions_walk,
                  color: const Color(0xFF4CAF50),
                  value: '${stats.walkCount}회',
                  label: '산책 횟수',
                ),
                _StatItem(
                  icon: Icons.straighten,
                  color: Colors.blue,
                  value: stats.distanceText,
                  label: '총 거리',
                ),
                _StatItem(
                  icon: Icons.timer,
                  color: Colors.orange,
                  value: stats.durationText,
                  label: '총 시간',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatItem extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String value;
  final String label;

  const _StatItem({
    required this.icon,
    required this.color,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: color, size: 22),
        ),
        const SizedBox(height: 8),
        Text(
          value,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
      ],
    );
  }
}

class _DogCard extends StatelessWidget {
  final Dog dog;

  const _DogCard({required this.dog});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => DogDetailScreen(dog: dog)),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 8,
            ),
          ],
        ),
        child: Row(
          children: [
            // 프로필 이미지
            CircleAvatar(
              radius: 28,
              backgroundColor: const Color(0xFFE8F5E9),
              backgroundImage: _dogImageProvider(dog.profileImage),
              child: dog.profileImage == null
                  ? const DogFaceIcon(size: 40)
                  : null,
            ),
            const SizedBox(width: 14),

            // 정보
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          dog.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      if (dog.genderLabel.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: dog.gender == 'MALE'
                                ? Colors.blue.withValues(alpha: 0.1)
                                : Colors.pink.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            dog.genderLabel,
                            style: TextStyle(
                              fontSize: 11,
                              color: dog.gender == 'MALE'
                                  ? Colors.blue
                                  : Colors.pink,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                      if (dog.isNeutered) ...[
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.purple.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            '중성화',
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.purple,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (dog.breed != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      dog.breed!,
                      style: const TextStyle(fontSize: 13, color: Colors.grey),
                    ),
                  ],
                  if (dog.weightKg != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      '${dog.weightKg!.toStringAsFixed(1)}kg',
                      style: const TextStyle(fontSize: 13, color: Colors.grey),
                    ),
                  ],
                ],
              ),
            ),

            const Icon(Icons.chevron_right, color: Colors.grey),
          ],
        ),
      ),
    );
  }
}

class _EmptyDogs extends StatelessWidget {
  final VoidCallback onAdd;

  const _EmptyDogs({required this.onAdd});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: GestureDetector(
        onTap: onAdd,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: const Color(0xFF4CAF50).withValues(alpha: 0.3),
              style: BorderStyle.solid,
            ),
          ),
          child: const Column(
            children: [
              Icon(
                Icons.add_circle_outline,
                size: 40,
                color: Color(0xFF4CAF50),
              ),
              SizedBox(height: 8),
              Text(
                '반려견을 등록해주세요',
                style: TextStyle(color: Colors.grey, fontSize: 14),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoadingCard extends StatelessWidget {
  final double height;

  const _LoadingCard({required this.height});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Center(child: CircularProgressIndicator()),
      ),
    );
  }
}
