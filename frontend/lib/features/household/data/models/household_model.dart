class HouseholdMember {
  final int userId;
  final String nickname;
  final String? profileImage;
  final String role;

  HouseholdMember({
    required this.userId,
    required this.nickname,
    this.profileImage,
    required this.role,
  });

  bool get isOwner => role == 'OWNER';

  factory HouseholdMember.fromJson(Map<String, dynamic> json) =>
      HouseholdMember(
        userId: json['userId'],
        nickname: json['nickname'],
        profileImage: json['profileImage'],
        role: json['role'],
      );
}

class Household {
  final int id;
  final String name;
  final String? inviteCode;
  final String? inviteCodeExpiresAt;
  final List<HouseholdJoinApplicant> joinRequests;
  final List<HouseholdMember> members;

  Household({
    required this.id,
    required this.name,
    this.inviteCode,
    this.inviteCodeExpiresAt,
    this.joinRequests = const [],
    required this.members,
  });

  DateTime? get inviteExpiry {
    final value = inviteCodeExpiresAt;
    if (value == null) return null;
    final zoned = RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(value)
        ? value
        : '$value+09:00';
    return DateTime.tryParse(zoned)?.toLocal();
  }

  bool get hasValidInviteCode =>
      inviteCode != null && (inviteExpiry?.isAfter(DateTime.now()) ?? false);

  factory Household.fromJson(Map<String, dynamic> json) => Household(
    id: json['id'],
    name: json['name'],
    inviteCode: json['inviteCode'],
    inviteCodeExpiresAt: json['inviteCodeExpiresAt'],
    joinRequests: (json['joinRequests'] as List? ?? [])
        .map((e) => HouseholdJoinApplicant.fromJson(e))
        .toList(),
    members: (json['members'] as List)
        .map((m) => HouseholdMember.fromJson(m))
        .toList(),
  );
}

class HouseholdJoinApplicant {
  final int id;
  final String nickname;
  HouseholdJoinApplicant({required this.id, required this.nickname});
  factory HouseholdJoinApplicant.fromJson(Map<String, dynamic> json) =>
      HouseholdJoinApplicant(id: json['id'], nickname: json['nickname']);
}

class HouseholdJoinStatus {
  final int id;
  final String householdName;
  final String expiresAt;
  HouseholdJoinStatus({
    required this.id,
    required this.householdName,
    required this.expiresAt,
  });
  factory HouseholdJoinStatus.fromJson(Map<String, dynamic> json) =>
      HouseholdJoinStatus(
        id: json['id'],
        householdName: json['householdName'],
        expiresAt: json['expiresAt'],
      );
}
