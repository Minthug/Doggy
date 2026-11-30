import 'dart:async';
import '../../../../core/providers/household_change_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/models/household_model.dart';
import '../../data/repositories/household_repository.dart';
import '../../domain/providers/household_provider.dart';
import '../../../dog/domain/providers/dog_provider.dart';
import '../../../home/domain/providers/home_provider.dart';

class HouseholdScreen extends ConsumerStatefulWidget {
  const HouseholdScreen({super.key});

  @override
  ConsumerState<HouseholdScreen> createState() => _HouseholdScreenState();
}

class _HouseholdScreenState extends ConsumerState<HouseholdScreen> {
  @override
  void initState() {
    super.initState();
    final previous = ref.read(myHouseholdProvider);
    if (previous.hasValue || previous.hasError) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.invalidate(myHouseholdProvider);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final householdAsync = ref.watch(myHouseholdProvider);

    final container = ProviderScope.containerOf(context, listen: false);
    Future<void> refresh() async {
      final ready = Completer<void>();
      // Observe failures even if the screen closes before a reader subscribes.
      ready.future.ignore();
      container.read(householdChangeProvider.notifier).state = ready.future;
      container.invalidate(myHouseholdProvider);
      container.invalidate(myDogsProvider);
      container.invalidate(pendingHouseholdJoinProvider);
      try {
        await Future.wait([clearHouseholdCache(), clearDogsCache()]);
        ready.complete();
      } catch (error, stack) {
        ready.completeError(error, stack);
      }
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          '가족 관리',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            onPressed: refresh,
            icon: const Icon(Icons.refresh),
            tooltip: '가족 정보 새로고침',
          ),
        ],
      ),
      body: householdAsync.when(
        skipLoadingOnRefresh: false,
        data: (household) => household == null
            ? _NoHouseholdView(onRefresh: refresh)
            : _HouseholdView(household: household, onRefresh: refresh),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('가족 정보를 불러오지 못했어요.'),
              TextButton(onPressed: refresh, child: const Text('다시 불러오기')),
            ],
          ),
        ),
      ),
    );
  }
}

// 가구 없음 — 생성 or 참여
class _NoHouseholdView extends ConsumerWidget {
  final Future<void> Function() onRefresh;

  const _NoHouseholdView({required this.onRefresh});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = ref.watch(pendingHouseholdJoinProvider);
    if (pending.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (pending.hasError) {
      return Center(
        child: TextButton(
          onPressed: onRefresh,
          child: const Text('가입 신청 상태 다시 불러오기'),
        ),
      );
    }
    final request = pending.valueOrNull;
    if (request != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.hourglass_top,
                size: 48,
                color: Color(0xFF4CAF50),
              ),
              const SizedBox(height: 16),
              const Text(
                '가족 가입 승인 대기 중',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Text(
                '${request.householdName} 관리자의 승인을 기다리고 있어요.\n승인 전에는 가족 정보가 공유되지 않아요.\n가입 신청은 24시간 후 만료돼요.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: onRefresh,
                child: const Text('승인 상태 새로고침'),
              ),
              TextButton(
                onPressed: () async {
                  try {
                    await ref
                        .read(householdRepositoryProvider)
                        .cancelJoinRequest();
                    await onRefresh();
                  } catch (_) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('신청을 취소하지 못했어요. 다시 시도해 주세요.'),
                        ),
                      );
                    }
                  }
                },
                child: const Text('신청 취소'),
              ),
            ],
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.home_outlined, size: 72, color: Color(0xFF4CAF50)),
          const SizedBox(height: 16),
          const Text(
            '아직 가구가 없어요',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            '가구를 만들거나 초대 코드로 가족에게 참여하세요.\n가구 강아지를 함께 산책 기록할 수 있어요.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey, fontSize: 14),
          ),
          const SizedBox(height: 40),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => _showCreateDialog(context, ref),
              icon: const Icon(Icons.add_home),
              label: const Text('가구 만들기'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF4CAF50),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _showJoinDialog(context, ref),
              icon: const Icon(Icons.vpn_key_outlined),
              label: const Text('초대 코드로 참여'),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF4CAF50),
                side: const BorderSide(color: Color(0xFF4CAF50)),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showCreateDialog(BuildContext context, WidgetRef ref) {
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('가구 만들기'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            hintText: '예) 김씨 가족',
            labelText: '가구 이름',
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('취소'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF4CAF50),
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              if (ctrl.text.trim().isEmpty) return;
              Navigator.pop(ctx);
              try {
                await ref
                    .read(householdRepositoryProvider)
                    .create(ctrl.text.trim());
                await onRefresh();
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('가구 생성에 실패했습니다')),
                  );
                }
              }
            },
            child: const Text('만들기'),
          ),
        ],
      ),
    );
  }

  void _showJoinDialog(BuildContext context, WidgetRef ref) {
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('초대 코드로 참여'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            hintText: '20자리 코드 입력',
            labelText: '초대 코드',
          ),
          autofocus: true,
          maxLength: 20,
          textCapitalization: TextCapitalization.characters,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('취소'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF4CAF50),
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              if (ctrl.text.trim().isEmpty) return;
              Navigator.pop(ctx);
              try {
                await ref
                    .read(householdRepositoryProvider)
                    .join(ctrl.text.trim());
                await onRefresh();
              } on DioException catch (error) {
                if (context.mounted) {
                  final tooManyRequests = error.response?.statusCode == 429;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        tooManyRequests
                            ? '참여 시도가 너무 많아요. 잠시 후 다시 시도해 주세요.'
                            : '유효하지 않거나 만료된 초대 코드입니다',
                      ),
                    ),
                  );
                }
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('가구 참여에 실패했습니다')),
                  );
                }
              }
            },
            child: const Text('참여'),
          ),
        ],
      ),
    );
  }
}

// 가구 있음 — 현황 표시
class _HouseholdView extends ConsumerStatefulWidget {
  final Household household;
  final Future<void> Function() onRefresh;

  const _HouseholdView({required this.household, required this.onRefresh});

  @override
  ConsumerState<_HouseholdView> createState() => _HouseholdViewState();
}

class _HouseholdViewState extends ConsumerState<_HouseholdView> {
  bool _transferring = false;

  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(userProfileProvider).valueOrNull?.id;
    final isOwner = widget.household.members.any(
      (member) => member.userId == userId && member.isOwner,
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          // 가구 이름 + 초대 코드
          Container(
            width: double.infinity,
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
              children: [
                const Icon(Icons.home, size: 40, color: Color(0xFF4CAF50)),
                const SizedBox(height: 8),
                Text(
                  widget.household.name,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 16),
                if (isOwner) ...[
                  const Text(
                    '초대 코드',
                    style: TextStyle(color: Colors.grey, fontSize: 13),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.household.hasValidInviteCode
                              ? widget.household.inviteCode!
                              : '사용 가능한 코드가 없어요',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1,
                            color: Color(0xFF4CAF50),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        icon: const Icon(
                          Icons.copy,
                          size: 20,
                          color: Colors.grey,
                        ),
                        onPressed: !widget.household.hasValidInviteCode
                            ? null
                            : () {
                                Clipboard.setData(
                                  ClipboardData(
                                    text: widget.household.inviteCode!,
                                  ),
                                );
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('초대 코드가 복사됐습니다'),
                                  ),
                                );
                              },
                      ),
                    ],
                  ),
                  if (widget.household.hasValidInviteCode)
                    Text(
                      '${widget.household.inviteExpiry!.hour.toString().padLeft(2, '0')}:${widget.household.inviteExpiry!.minute.toString().padLeft(2, '0')}까지 사용 가능',
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  const Text(
                    '30분 유효 · 한 번의 가입 신청에만 사용해요.',
                    style: TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                ] else
                  const Text('초대와 가입 승인은 가족 관리자가 진행해요.'),
                // 오너만 코드 재발급 가능
                if (isOwner)
                  TextButton(
                    onPressed: _transferring
                        ? null
                        : () => _refreshCode(context, ref),
                    child: const Text(
                      '코드 재발급',
                      style: TextStyle(color: Colors.grey),
                    ),
                  ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          if (isOwner && widget.household.joinRequests.isNotEmpty) ...[
            const Text(
              '가입 승인 대기',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            for (final request in widget.household.joinRequests)
              ListTile(
                title: Text(request.nickname),
                subtitle: const Text('승인 전에는 가족 정보에 접근할 수 없어요.'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton(
                      onPressed: _transferring
                          ? null
                          : () => _confirmJoinRequest(context, request, false),
                      child: const Text('거절'),
                    ),
                    TextButton(
                      onPressed: _transferring
                          ? null
                          : () => _confirmJoinRequest(context, request, true),
                      child: const Text('승인'),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
          ],

          // 멤버 목록
          Container(
            width: double.infinity,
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
                  '가족 ${widget.household.members.length}명',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                ...widget.household.members.map(
                  (member) => _MemberRow(
                    member: member,
                    onTransfer: isOwner && !member.isOwner && !_transferring
                        ? () => _confirmTransfer(context, member)
                        : null,
                    onRemove: isOwner && !member.isOwner && !_transferring
                        ? () => _confirmRemove(context, member)
                        : null,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          // 탈퇴 버튼
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _transferring
                  ? null
                  : () => _confirmLeave(context, ref),
              icon: const Icon(Icons.exit_to_app, color: Colors.red),
              label: const Text('가구 탈퇴', style: TextStyle(color: Colors.red)),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Colors.red),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmJoinRequest(
    BuildContext context,
    HouseholdJoinApplicant request,
    bool approve,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(approve ? '가입 승인' : '가입 거절'),
        content: Text(
          '${request.nickname}님의 가입을 ${approve ? '승인' : '거절'}할까요?${approve ? '\n승인 후 반려견 정보와 새로 시작한 산책 기록을 공유하게 돼요.' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('취소'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(approve ? '승인하기' : '거절하기'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _performAction(
      () => approve
          ? ref.read(householdRepositoryProvider).approveJoinRequest(request.id)
          : ref.read(householdRepositoryProvider).rejectJoinRequest(request.id),
      '가입 신청을 처리하지 못했어요. 다시 시도해 주세요.',
    );
  }

  Future<void> _confirmRemove(
    BuildContext context,
    HouseholdMember target,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('가족에서 내보내기'),
        content: Text(
          '${target.nickname}님을 가족에서 내보낼까요?\n이후 가족 반려견과 산책 기록을 새로 조회할 수 없어요. 이 보호자가 등록한 반려견은 가족 공유에서 제외돼요.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('취소'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('내보내기'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _performAction(
      () => ref.read(householdRepositoryProvider).removeMember(target.userId),
      '구성원을 내보내지 못했어요. 다시 시도해 주세요.',
    );
  }

  Future<void> _performAction(
    Future<void> Function() action,
    String failure,
  ) async {
    if (_transferring) return;
    final refresh = widget.onRefresh;
    setState(() => _transferring = true);
    try {
      await action();
      await refresh();
    } on DioException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(failure)));
      }
      if ([400, 403, 404].contains(error.response?.statusCode)) await refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(failure)));
      }
    } finally {
      if (mounted) setState(() => _transferring = false);
    }
  }

  Future<void> _confirmTransfer(
    BuildContext context,
    HouseholdMember target,
  ) async {
    if (_transferring) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('가족 관리자 위임'),
        content: Text(
          '${target.nickname}님에게 가족 관리 권한을 넘길까요?\n위임하면 나는 일반 구성원이 됩니다. 반려견과 산책 기록은 그대로 유지돼요.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('취소'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('위임하기'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _transferring) return;
    setState(() => _transferring = true);
    final refresh = widget.onRefresh;
    try {
      await ref.read(householdRepositoryProvider).transferOwner(target.userId);
      await refresh();
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('관리자 위임에 실패했습니다. 다시 시도해 주세요.')),
        );
      }
    } finally {
      if (mounted) setState(() => _transferring = false);
    }
  }

  Future<void> _refreshCode(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('코드 재발급'),
        content: const Text('기존 초대 코드는 더 이상 사용할 수 없어요. 재발급할까요?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('취소'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF4CAF50),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('재발급'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final refresh = widget.onRefresh;
    try {
      await ref.read(householdRepositoryProvider).refreshInviteCode();
      await refresh();
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('재발급에 실패했습니다')));
      }
    }
  }

  Future<void> _confirmLeave(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('가구 탈퇴'),
        content: const Text('탈퇴하면 가구 강아지에 접근할 수 없어요. 정말 탈퇴할까요?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('취소'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('탈퇴', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final refresh = widget.onRefresh;
    try {
      await ref.read(householdRepositoryProvider).leave();
      await refresh();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }
}

class _MemberRow extends StatelessWidget {
  final HouseholdMember member;

  final VoidCallback? onTransfer;
  final VoidCallback? onRemove;
  const _MemberRow({required this.member, this.onTransfer, this.onRemove});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: const Color(0xFFE8F5E9),
            backgroundImage: member.profileImage != null
                ? NetworkImage(member.profileImage!)
                : null,
            child: member.profileImage == null
                ? const Icon(Icons.person, size: 20, color: Color(0xFF4CAF50))
                : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              member.nickname,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: member.isOwner
                  ? const Color(0xFF4CAF50).withValues(alpha: 0.1)
                  : Colors.grey.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              member.isOwner ? '관리자' : '구성원',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: member.isOwner ? const Color(0xFF4CAF50) : Colors.grey,
              ),
            ),
          ),
          if (onTransfer != null)
            TextButton(onPressed: onTransfer, child: const Text('관리자 위임')),
          if (onRemove != null)
            IconButton(
              onPressed: onRemove,
              icon: const Icon(Icons.person_remove_outlined),
              tooltip: '${member.nickname} 내보내기',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 48),
            ),
        ],
      ),
    );
  }
}
