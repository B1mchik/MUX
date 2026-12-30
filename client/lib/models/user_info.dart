// Matches one item in server's {"type":"users","list":[{"user":"...","pubkey":"..."}]}
class UserInfo {
  final String user;
  final String pubkey;

  const UserInfo({
    required this.user,
    required this.pubkey,
  });

  factory UserInfo.fromJson(Map<String, dynamic> json) {
    return UserInfo(
      user: json['user'] as String? ?? '',
      pubkey: json['pubkey'] as String? ?? '',
    );
  }
}
