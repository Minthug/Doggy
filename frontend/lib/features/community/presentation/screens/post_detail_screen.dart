import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../home/domain/providers/home_provider.dart';
import '../../data/models/community_post_model.dart';
import '../../data/repositories/community_repository.dart';
import 'create_post_screen.dart';

class PostDetailScreen extends ConsumerStatefulWidget {
  final int postId;
  const PostDetailScreen({super.key, required this.postId});

  @override
  ConsumerState<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends ConsumerState<PostDetailScreen> {
  CommunityPost? _post;
  List<CommunityPost> _sightings = [];
  bool _loading = true;
  Object? _loadError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _loadError = null;
      });
    }
    try {
      final repo = ref.read(communityRepositoryProvider);
      final post = await repo.getPost(widget.postId);
      List<CommunityPost> sightings = [];
      if (post.type == PostType.LOST) {
        sightings = await repo.getSightings(widget.postId);
      }
      if (mounted) {
        setState(() {
          _post = post;
          _sightings = sightings;
          _loading = false;
          _loadError = null;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _post = null;
          _loading = false;
          _loadError = error;
        });
      }
    }
  }

  Future<void> _resolve() async {
    try {
      final post = await ref
          .read(communityRepositoryProvider)
          .resolve(widget.postId);
      if (mounted) setState(() => _post = post);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('실패: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _delete() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('게시글 삭제'),
        content: const Text('삭제하면 복구할 수 없습니다.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('취소'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('삭제', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await ref.read(communityRepositoryProvider).delete(widget.postId);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('삭제 실패: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_post == null) {
      return Scaffold(
        appBar: AppBar(),
        body: _PostDetailErrorView(error: _loadError, onRetry: _load),
      );
    }

    final post = _post!;
    final myId = ref.watch(userProfileProvider).valueOrNull?.id;
    final isMyPost = myId != null && myId == post.userId;
    final isResolved = post.status == PostStatus.RESOLVED;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0,
        title: Row(
          children: [
            _TypeBadge(type: post.type),
            if (isResolved) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.grey[200],
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  post.userId == null ? '종료됨' : '해결완료',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ),
            ],
          ],
        ),
        actions: [
          if (isMyPost)
            PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'resolve') _resolve();
                if (v == 'delete') _delete();
              },
              itemBuilder: (_) => [
                if (!isResolved)
                  const PopupMenuItem(value: 'resolve', child: Text('해결완료 처리')),
                const PopupMenuItem(
                  value: 'delete',
                  child: Text('삭제', style: TextStyle(color: Colors.red)),
                ),
              ],
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              post.title,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _AuthorAvatar(post: post),
                const SizedBox(width: 8),
                Text(
                  post.nickname,
                  style: const TextStyle(
                    fontWeight: FontWeight.w500,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  _timeAgo(post.createdAt),
                  style: const TextStyle(color: Colors.grey, fontSize: 13),
                ),
              ],
            ),
            const SizedBox(height: 20),
            if (post.imageUrls.isNotEmpty) ...[
              _PostImageGallery(imageUrls: post.imageUrls),
              const SizedBox(height: 20),
            ],
            if (post.type.isReview) ...[
              _ReviewScorePanel(post: post),
              const SizedBox(height: 20),
            ],
            const Divider(),
            const SizedBox(height: 16),
            Text(
              post.content,
              style: const TextStyle(fontSize: 15, height: 1.6),
            ),
            if (post.type.isReview) ...[
              const SizedBox(height: 20),
              _ReviewNotes(post: post),
            ],
            if (post.type == PostType.LOST ||
                post.type == PostType.FOUND ||
                post.type == PostType.ADOPTION) ...[
              const SizedBox(height: 24),
              const Divider(),
              const SizedBox(height: 16),
              const Text(
                '상세 정보',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              const SizedBox(height: 12),
              _InfoRow(
                icon: Icons.pets,
                label: '이름',
                value: post.dogName ?? '-',
              ),
              _InfoRow(
                icon: Icons.info_outline,
                label: '견종',
                value: post.breed ?? '-',
              ),
              if (post.type != PostType.ADOPTION)
                _InfoRow(
                  icon: Icons.access_time,
                  label: '시간',
                  value: post.lastSeenAt != null
                      ? _formatDateTime(post.lastSeenAt!)
                      : '-',
                ),
              _InfoRow(
                icon: Icons.location_on_outlined,
                label: post.type == PostType.ADOPTION ? '지역' : '장소',
                value: post.lastSeenArea ?? '-',
              ),
              if (post.userId != null)
                _InfoRow(
                  icon: Icons.phone_outlined,
                  label: '연락처',
                  value: post.contactInfo ?? '-',
                )
              else
                const Text('작성자가 탈퇴하여 연락할 수 없는 게시글입니다.'),
            ],
            // 목격 제보 목록 (실종 게시글에만)
            if (post.type == PostType.LOST) ...[
              const SizedBox(height: 24),
              const Divider(),
              const SizedBox(height: 16),
              Row(
                children: [
                  Text(
                    '목격 제보 ${_sightings.length}건',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  const Spacer(),
                  if (!isResolved && post.userId != null)
                    TextButton.icon(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              CreatePostScreen(relatedLostPost: post),
                        ),
                      ).then((_) => _load()),
                      icon: const Icon(Icons.visibility_outlined, size: 16),
                      label: const Text('목격 신고'),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.orange,
                        backgroundColor: Colors.orange.withValues(alpha: 0.1),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              if (_sightings.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  decoration: BoxDecoration(
                    color: Colors.grey[50],
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Column(
                    children: [
                      Text('👀', style: TextStyle(fontSize: 28)),
                      SizedBox(height: 6),
                      Text(
                        '아직 목격 제보가 없어요',
                        style: TextStyle(color: Colors.grey, fontSize: 13),
                      ),
                    ],
                  ),
                )
              else
                ..._sightings.map(
                  (s) => _SightingCard(
                    sighting: s,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => PostDetailScreen(postId: s.id),
                      ),
                    ).then((_) => _load()),
                  ),
                ),
            ],

            // 지도 (lat/lng 있을 때만)
            if (post.lat != null && post.lng != null) ...[
              const SizedBox(height: 20),
              const Text(
                '마지막 목격 위치',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  height: 220,
                  child: NaverMap(
                    options: NaverMapViewOptions(
                      initialCameraPosition: NCameraPosition(
                        target: NLatLng(post.lat!, post.lng!),
                        zoom: 15,
                      ),
                      scrollGesturesEnable: false,
                      zoomGesturesEnable: false,
                      tiltGesturesEnable: false,
                      rotationGesturesEnable: false,
                      locationButtonEnable: false,
                    ),
                    onMapReady: (ctrl) {
                      ctrl.addOverlay(
                        NMarker(
                          id: 'location',
                          position: NLatLng(post.lat!, post.lng!),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _timeAgo(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return '방금 전';
    if (diff.inHours < 1) return '${diff.inMinutes}분 전';
    if (diff.inDays < 1) return '${diff.inHours}시간 전';
    if (diff.inDays < 7) return '${diff.inDays}일 전';
    return '${dt.year}.${dt.month}.${dt.day}';
  }

  String _formatDateTime(DateTime dt) {
    return '${dt.year}.${dt.month.toString().padLeft(2, '0')}.${dt.day.toString().padLeft(2, '0')}'
        ' ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }
}

class _PostDetailErrorView extends StatelessWidget {
  final Object? error;
  final VoidCallback onRetry;

  const _PostDetailErrorView({required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_outlined,
              size: 42,
              color: Color(0xFF9E9E9E),
            ),
            const SizedBox(height: 14),
            Text(
              _messageFor(error),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFF616161),
                fontSize: 15,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('다시 시도'),
            ),
          ],
        ),
      ),
    );
  }

  String _messageFor(Object? error) {
    if (error is DioException) {
      final statusCode = error.response?.statusCode;
      if (statusCode == 404) {
        return '게시글을 찾을 수 없습니다.\n삭제되었거나 존재하지 않는 글이에요.';
      }
      if (statusCode == 401) {
        return '로그인이 필요합니다.\n다시 로그인한 뒤 이용해 주세요.';
      }
      if (statusCode != null && statusCode >= 500) {
        return '서버에서 문제가 발생했습니다.\n잠시 후 다시 시도해 주세요.';
      }
      if (error.type == DioExceptionType.connectionError ||
          error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.sendTimeout) {
        return '게시글을 불러오지 못했습니다.\n네트워크 상태를 확인해 주세요.';
      }
    }
    return '게시글을 불러오지 못했습니다.\n잠시 후 다시 시도해 주세요.';
  }
}

class _PostImageGallery extends StatefulWidget {
  final List<String> imageUrls;

  const _PostImageGallery({required this.imageUrls});

  @override
  State<_PostImageGallery> createState() => _PostImageGalleryState();
}

class _AuthorAvatar extends StatelessWidget {
  final CommunityPost post;

  const _AuthorAvatar({required this.post});

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      color: const Color(0xFF4CAF50).withValues(alpha: 0.2),
      alignment: Alignment.center,
      child: Text(
        post.nickname.isNotEmpty ? post.nickname[0] : '?',
        style: const TextStyle(
          fontSize: 11,
          color: Color(0xFF4CAF50),
          fontWeight: FontWeight.bold,
        ),
      ),
    );
    final profileImage = post.profileImage;

    return ClipOval(
      child: SizedBox.square(
        dimension: 24,
        child: profileImage == null || profileImage.isEmpty
            ? fallback
            : Image.network(
                profileImage,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => fallback,
              ),
      ),
    );
  }
}

class _PostImageGalleryState extends State<_PostImageGallery> {
  int _currentIndex = 0;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: AspectRatio(
        aspectRatio: 4 / 3,
        child: Stack(
          fit: StackFit.expand,
          children: [
            PageView.builder(
              itemCount: widget.imageUrls.length,
              onPageChanged: (index) => setState(() => _currentIndex = index),
              itemBuilder: (context, index) => Image.network(
                widget.imageUrls[index],
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  color: Colors.grey[100],
                  alignment: Alignment.center,
                  child: const Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.broken_image_outlined, color: Colors.grey),
                      SizedBox(height: 6),
                      Text(
                        '사진을 불러오지 못했어요',
                        style: TextStyle(color: Colors.grey, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (widget.imageUrls.length > 1)
              Positioned(
                right: 10,
                top: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    '${_currentIndex + 1}/${widget.imageUrls.length}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SightingCard extends StatelessWidget {
  final CommunityPost sighting;
  final VoidCallback onTap;
  const _SightingCard({required this.sighting, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.orange.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.orange.withValues(alpha: 0.2)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('👀', style: TextStyle(fontSize: 20)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        sighting.nickname,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                      const Spacer(),
                      if (sighting.lastSeenAt != null)
                        Text(
                          _fmt(sighting.lastSeenAt!),
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.grey,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    sighting.content,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, color: Colors.black87),
                  ),
                  if (sighting.lastSeenArea != null) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(
                          Icons.location_on_outlined,
                          size: 12,
                          color: Colors.grey,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          sighting.lastSeenArea!,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Colors.grey, size: 18),
          ],
        ),
      ),
    );
  }

  String _fmt(DateTime dt) =>
      '${dt.month}/${dt.day} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
}

class _ReviewScorePanel extends StatelessWidget {
  final CommunityPost post;
  const _ReviewScorePanel({required this.post});

  @override
  Widget build(BuildContext context) {
    final rating = post.ratingPercent ?? 0;
    final color = _ratingColor(rating);
    final verdict = _ratingVerdict(rating);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: color, width: 4),
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$rating%',
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.w900,
                      fontSize: 26,
                    ),
                  ),
                  Text(
                    verdict,
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '보호자 추천도',
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  post.productName ?? '제품명 없음',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  post.reviewSummary ?? '한줄평 없음',
                  style: TextStyle(color: Colors.grey[700], fontSize: 14),
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: rating / 100,
                    minHeight: 9,
                    backgroundColor: Colors.white,
                    valueColor: AlwaysStoppedAnimation<Color>(color),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Color _ratingColor(int rating) {
    if (rating >= 70) return const Color(0xFF2E7D32);
    if (rating >= 45) return const Color(0xFFFF9800);
    return const Color(0xFFD32F2F);
  }

  String _ratingVerdict(int rating) {
    if (rating >= 70) return '추천';
    if (rating >= 45) return '보통';
    return '비추천';
  }
}

class _ReviewNotes extends StatelessWidget {
  final CommunityPost post;
  const _ReviewNotes({required this.post});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _NoteBox(
            title: '좋았던 점',
            value: post.pros,
            color: const Color(0xFF2E7D32),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _NoteBox(
            title: '아쉬운 점',
            value: post.cons,
            color: const Color(0xFFFF9800),
          ),
        ),
      ],
    );
  }
}

class _NoteBox extends StatelessWidget {
  final String title;
  final String? value;
  final Color color;

  const _NoteBox({
    required this.title,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: color,
              fontSize: 13,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value == null || value!.trim().isEmpty ? '-' : value!,
            style: const TextStyle(fontSize: 13, height: 1.35),
          ),
        ],
      ),
    );
  }
}

class _TypeBadge extends StatelessWidget {
  final PostType type;
  const _TypeBadge({required this.type});

  @override
  Widget build(BuildContext context) {
    Color color;
    switch (type) {
      case PostType.LOST:
        color = Colors.red;
        break;
      case PostType.FOUND:
        color = Colors.orange;
        break;
      case PostType.ADOPTION:
        color = const Color(0xFF7C4DFF);
        break;
      case PostType.FOOD_REVIEW:
        color = const Color(0xFF2E7D32);
        break;
      case PostType.SUPPLY_REVIEW:
        color = const Color(0xFF1565C0);
        break;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        type.label,
        style: TextStyle(
          fontSize: 12,
          color: color,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Icon(icon, size: 18, color: Colors.grey),
          const SizedBox(width: 8),
          Text(
            '$label  ',
            style: const TextStyle(color: Colors.grey, fontSize: 14),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}
