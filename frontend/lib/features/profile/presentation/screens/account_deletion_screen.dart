import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../auth/domain/providers/auth_provider.dart';

class AccountDeletionScreen extends ConsumerStatefulWidget {
  const AccountDeletionScreen({super.key});
  @override
  ConsumerState<AccountDeletionScreen> createState() =>
      _AccountDeletionScreenState();
}

class _AccountDeletionScreenState extends ConsumerState<AccountDeletionScreen> {
  final _confirmation = TextEditingController();
  final _password = TextEditingController();
  bool _deleting = false;
  String? _error;
  bool _reauthRequired = false;

  @override
  void dispose() {
    _confirmation.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (_deleting || _confirmation.text.trim() != '탈퇴') return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('정말 탈퇴할까요?'),
        content: const Text(
          '개인정보와 본인 산책·사진을 삭제합니다. 게시글 본문은 작성자를 탈퇴한 사용자로 바꿔 남기며, 첨부 사진·연락처·위치 정보는 삭제합니다.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('취소'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('탈퇴하기'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _deleting = true;
      _error = null;
      _reauthRequired = false;
    });
    try {
      await ref.read(authActionProvider).deleteAccount(_password.text);
    } catch (error) {
      if (!mounted) return;
      final body = error is DioException ? error.response?.data : null;
      setState(() {
        _reauthRequired =
            error is DioException && error.response?.statusCode == 409;
        _error = body is Map && body['message'] is String
            ? body['message'] as String
            : '탈퇴 처리에 실패했어요. 연결 상태를 확인하고 다시 시도해주세요.';
      });
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_deleting,
    child: Scaffold(
      appBar: AppBar(title: const Text('회원 탈퇴')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text(
            '탈퇴하기 전에 확인해주세요',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          const Text(
            '이메일·연락처·생년월일·집주소·개인 프로필과 본인이 작성한 산책 기록·사진을 삭제합니다. 사진 정리가 실패하면 자동으로 재시도하며 정리 중인 사진은 열 수 없어요.',
            style: TextStyle(height: 1.6),
          ),
          const SizedBox(height: 12),
          const Text(
            '게시글은 작성자를 ‘탈퇴한 사용자’로 표시하고 본문을 유지합니다. 첨부 사진·연락처·위치 정보는 삭제하며 실종·목격·입양 글은 종료합니다. 본문에 직접 적은 개인정보나 남기고 싶지 않은 글은 탈퇴 전에 삭제해주세요.',
            style: TextStyle(height: 1.6),
          ),
          const SizedBox(height: 12),
          const Text(
            '마킹 방문 건수와 확인 답변 건수만 개인·위치·시각 정보가 없는 전체 누적 통계로 남습니다.',
            style: TextStyle(height: 1.6),
          ),
          const SizedBox(height: 12),
          const Text(
            '공유 반려견은 남은 가족 관리자에게 인계하고 다른 가족의 기록은 유지합니다. 탈퇴자가 올린 반려견 사진은 삭제됩니다. 가족 관리자라면 먼저 가족 관리에서 권한을 위임해주세요.',
            style: TextStyle(height: 1.6),
          ),
          const SizedBox(height: 12),
          const Text(
            '백업은 내부 72시간·외부 30일 만료 정책으로 정리하며, 복원할 때 탈퇴 정보를 다시 삭제합니다. 재삭제용 최소 기록에는 37일 만료 정책을 적용합니다. 오류로 처리를 확정하지 못한 기록은 해결 전까지 보관하며 복원을 중단합니다. 소셜 서비스 자체의 계정·사진은 별도로 관리해주세요.',
            style: TextStyle(color: Colors.deepOrange, height: 1.6),
          ),
          const SizedBox(height: 12),
          const Text(
            '소셜 가입은 카카오·네이버·구글과 Doggy의 연결도 해제합니다. 연결 정보가 만료됐다면 같은 소셜 계정으로 다시 로그인한 뒤 탈퇴를 진행해주세요. 소셜 계정 자체는 삭제하지 않습니다.',
            style: TextStyle(height: 1.6),
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _password,
            enabled: !_deleting,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: '현재 비밀번호',
              helperText: '이메일 가입 계정만 입력해주세요. 소셜 가입은 비워두세요.',
              helperMaxLines: 2,
            ),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _confirmation,
            enabled: !_deleting,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: '확인 문구',
              hintText: '탈퇴를 입력해주세요',
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(_error!, style: const TextStyle(color: Colors.red)),
            ),
          if (_reauthRequired)
            TextButton(
              onPressed: _deleting
                  ? null
                  : () => Navigator.pushNamed(context, '/login'),
              child: const Text('소셜 계정으로 다시 로그인'),
            ),
          const SizedBox(height: 24),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: _deleting || _confirmation.text.trim() != '탈퇴'
                ? null
                : _delete,
            child: Text(_deleting ? '탈퇴 처리 중…' : '회원 탈퇴'),
          ),
        ],
      ),
    ),
  );
}
