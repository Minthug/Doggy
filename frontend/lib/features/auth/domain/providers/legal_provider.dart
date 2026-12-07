import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/models/legal_documents.dart';
import '../../data/repositories/auth_repository.dart';

final legalDocumentsProvider = FutureProvider.autoDispose<LegalDocuments>((
  ref,
) {
  return ref.watch(authRepositoryProvider).getLegalDocuments();
});

final legalConsentStatusProvider = FutureProvider.autoDispose<bool>((ref) {
  return ref.watch(authRepositoryProvider).hasRequiredConsents();
});
