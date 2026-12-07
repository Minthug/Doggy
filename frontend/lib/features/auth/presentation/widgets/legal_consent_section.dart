import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/models/legal_documents.dart';
import '../../domain/providers/legal_provider.dart';

Future<void> showLegalDocument(
  BuildContext context,
  LegalDocument document,
) async {
  final container = ProviderScope.containerOf(context, listen: false);
  try {
    final latest = await container.refresh(legalDocumentsProvider.future);
    if (!context.mounted) return;
    final current = latest.documents.firstWhere(
      (item) => item.key == document.key,
    );
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(current.title)),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: SelectableText(
              current.content,
              style: const TextStyle(fontSize: 15, height: 1.7),
            ),
          ),
        ),
      ),
    );
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('약관을 불러오지 못했어요. 다시 시도해주세요.')),
      );
    }
  }
}

class LegalConsentSection extends ConsumerStatefulWidget {
  final ValueChanged<LegalConsent?> onChanged;
  final bool includeOptional;
  const LegalConsentSection({
    super.key,
    required this.onChanged,
    this.includeOptional = false,
  });

  @override
  ConsumerState<LegalConsentSection> createState() =>
      _LegalConsentSectionState();
}

class _LegalConsentSectionState extends ConsumerState<LegalConsentSection> {
  final _accepted = <String>{};
  String? _openingDocument;

  void _notify(LegalDocuments data) {
    final complete = data.documents
        .where((document) => document.required)
        .every((document) => _accepted.contains(document.key));
    widget.onChanged(
      complete
          ? LegalConsent(
              version: data.version,
              additionalInfoAccepted: _accepted.contains('ADDITIONAL_INFO'),
            )
          : null,
    );
  }

  Future<void> _open(LegalDocument document) async {
    if (_openingDocument != null) return;
    setState(() => _openingDocument = document.key);
    try {
      await showLegalDocument(context, document);
    } finally {
      if (mounted) setState(() => _openingDocument = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final documents = ref.watch(legalDocumentsProvider);
    ref.listen(legalDocumentsProvider, (previous, next) {
      if (next.isLoading || next.hasError) {
        widget.onChanged(null);
      } else if (next.valueOrNull != null) {
        if (previous?.valueOrNull?.version != next.valueOrNull!.version) {
          _accepted.clear();
        }
        _notify(next.valueOrNull!);
      }
    });
    return documents.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(16),
        child: Text('약관을 불러오고 있어요'),
      ),
      error: (_, _) => Column(
        children: [
          const Text('약관을 불러오지 못했어요. 내용을 확인한 뒤 동의해주세요.'),
          TextButton(
            onPressed: () => ref.invalidate(legalDocumentsProvider),
            child: const Text('약관 다시 불러오기'),
          ),
        ],
      ),
      data: (data) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '약관 동의',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          if (data.draft)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                '검토용 초안입니다. 운영자 정보와 정책 확정 전에는 정식 약관으로 사용할 수 없습니다.',
                style: TextStyle(fontSize: 12, color: Colors.deepOrange),
              ),
            ),
          for (final document in data.documents.where(
            (document) => document.required || widget.includeOptional,
          ))
            Row(
              children: [
                Expanded(
                  child: CheckboxListTile(
                    value: _accepted.contains(document.key),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    activeColor: const Color(0xFF4CAF50),
                    title: Text(
                      '[${document.required ? '필수' : '선택'}] ${document.title}',
                      style: const TextStyle(fontSize: 13),
                    ),
                    onChanged: (value) {
                      setState(() {
                        if (value == true) {
                          _accepted.add(document.key);
                        } else {
                          _accepted.remove(document.key);
                        }
                      });
                      _notify(data);
                    },
                  ),
                ),
                TextButton(
                  onPressed: _openingDocument != null ? null : () => _open(document),
                  child: Text(
                    _openingDocument == document.key ? '불러오는 중…' : '보기',
                    semanticsLabel: '${document.title} 보기',
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
