class LegalDocument {
  final String key;
  final String title;
  final bool required;
  final String content;

  const LegalDocument({
    required this.key,
    required this.title,
    required this.required,
    required this.content,
  });

  factory LegalDocument.fromJson(Map<String, dynamic> json) => LegalDocument(
    key: json['key'] as String,
    title: json['title'] as String,
    required: json['required'] as bool,
    content: json['content'] as String,
  );
}

class LegalDocuments {
  final String version;
  final bool draft;
  final List<LegalDocument> documents;
  const LegalDocuments({
    required this.version,
    required this.draft,
    required this.documents,
  });

  factory LegalDocuments.fromJson(Map<String, dynamic> json) => LegalDocuments(
    version: json['version'] as String,
    draft: json['draft'] as bool,
    documents: (json['documents'] as List)
        .map((item) => LegalDocument.fromJson(item as Map<String, dynamic>))
        .toList(),
  );
}

class LegalConsent {
  final String version;
  final bool additionalInfoAccepted;
  const LegalConsent({
    required this.version,
    this.additionalInfoAccepted = false,
  });

  Map<String, dynamic> toJson() => {
    'version': version,
    'termsAccepted': true,
    'privacyAccepted': true,
    'additionalInfoAccepted': additionalInfoAccepted,
  };
}
