import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/models/legal_documents.dart';
import '../../data/repositories/auth_repository.dart';
import '../../domain/providers/auth_provider.dart';
import '../../domain/providers/legal_provider.dart';
import '../widgets/legal_consent_section.dart';

class TermsAcceptanceScreen extends ConsumerStatefulWidget {
  const TermsAcceptanceScreen({super.key});

  @override
  ConsumerState<TermsAcceptanceScreen> createState() =>
      _TermsAcceptanceScreenState();
}

class _TermsAcceptanceScreenState extends ConsumerState<TermsAcceptanceScreen> {
  LegalConsent? _consent;
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    final consent = _consent;
    if (consent == null || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).acceptLegalConsent(consent);
      ref.invalidate(legalConsentStatusProvider);
    } catch (error) {
      final stale = error is DioException && error.response?.statusCode == 400;
      if (stale) ref.invalidate(legalDocumentsProvider);
      if (mounted) {
        setState(
          () => _error = stale
              ? '약관이 변경됐을 수 있어요. 내용을 다시 확인하고 동의해주세요.'
              : '동의를 저장하지 못했어요. 다시 시도해주세요.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('서비스 이용 동의')),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Text(
          'Doggy를 이용하기 전에 확인해주세요',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        const Text(
          '소셜 로그인으로 가입한 경우에도 같은 약관을 확인합니다. 기존 계정에 동의 기록이 없는 경우에도 한 번 확인해주세요.',
        ),
        const SizedBox(height: 24),
        AbsorbPointer(
          absorbing: _saving,
          child: LegalConsentSection(
            onChanged: (value) => setState(() => _consent = value),
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(_error!, style: const TextStyle(color: Colors.red)),
          ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: _consent == null || _saving ? null : _save,
          child: Text(_saving ? '저장 중…' : '동의하고 계속하기'),
        ),
        TextButton(
          onPressed: _saving
              ? null
              : () => ref.read(authActionProvider).logout(),
          child: const Text('동의하지 않고 로그아웃'),
        ),
      ],
    ),
  );
}
