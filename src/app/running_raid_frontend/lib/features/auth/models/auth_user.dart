class AuthUser {
  final int userId;
  final String nickname;
  final String role; // 'USER' or 'ADMIN'

  const AuthUser({
    required this.userId,
    required this.nickname,
    required this.role,
  });

  bool get isAdmin => role.toUpperCase() == 'ADMIN';

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    return AuthUser(
      userId: json['userId'] as int,
      nickname: json['nickname'] as String,
      role: (json['role'] as String?) ?? 'USER',
    );
  }
}