class PingAlert {
  final String encounterId;
  final int recipientUserId;
  final int sessionId;
  final String title;
  final String body;
  final DateTime expiresAt;

  const PingAlert({
    required this.encounterId,
    required this.recipientUserId,
    required this.sessionId,
    required this.title,
    required this.body,
    required this.expiresAt,
  });

  factory PingAlert.fromJson(Map<String, dynamic> json) => PingAlert(
    encounterId: json['encounterId'] as String,
    recipientUserId: int.parse(json['recipientUserId'].toString()),
    sessionId: int.parse(json['sessionId'].toString()),
    title: json['title'] as String,
    body: json['body'] as String,
    expiresAt: DateTime.parse(json['expiresAt'] as String),
  );
}
