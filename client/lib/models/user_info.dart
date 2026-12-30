import 'user_profile.dart';

class UserInfo {
  final String user;
  final String pubkey;
  final UserProfile profile;

  const UserInfo({
    required this.user,
    required this.pubkey,
    this.profile = const UserProfile(),
  });

  String get displayName =>
      profile.displayName.trim().isNotEmpty ? profile.displayName.trim() : user;

  UserInfo copyWith({
    String? pubkey,
    UserProfile? profile,
  }) {
    return UserInfo(
      user: user,
      pubkey: pubkey ?? this.pubkey,
      profile: profile ?? this.profile,
    );
  }

  factory UserInfo.fromJson(Map<String, dynamic> json) {
    final rawProf = json['profile'];
    final profile = rawProf is Map<String, dynamic>
        ? UserProfile.fromJson(rawProf)
        : const UserProfile();
    return UserInfo(
      user: json['user'] as String? ?? '',
      pubkey: json['pubkey'] as String? ?? '',
      profile: profile,
    );
  }
}
