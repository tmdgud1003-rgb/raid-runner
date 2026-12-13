import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

typedef AuthSessionMap = Map<String, String?>;

final secureStorageProvider = Provider<SecureStorageService>((ref) {
  return SecureStorageService();
});

class SecureStorageService {
  final _storage = const FlutterSecureStorage();

  static const _keyToken = 'access_token';
  static const _keyUserId = 'user_id';
  static const _keyEmail = 'user_email';
  static const _keyNickname = 'nickname';
  static const _keyRole = 'role';

  Future<void> saveAuthSession({
    required String token,
    required String userId,
    required String email,
    required String nickname,
    required String role,
  }) async {
    await Future.wait([
      _storage.write(key: _keyToken, value: token),
      _storage.write(key: _keyUserId, value: userId),
      _storage.write(key: _keyEmail, value: email),
      _storage.write(key: _keyNickname, value: nickname),
      _storage.write(key: _keyRole, value: role),
    ]);
  }

  Future<String?> getToken() => _storage.read(key: _keyToken);

  Future<AuthSessionMap> getAuthSession() async {
    final values = await Future.wait([
      _storage.read(key: _keyToken),
      _storage.read(key: _keyUserId),
      _storage.read(key: _keyEmail),
      _storage.read(key: _keyNickname),
      _storage.read(key: _keyRole),
    ]);
    return {
      'token': values[0],
      'userId': values[1],
      'email': values[2],
      'nickname': values[3],
      'role': values[4],
    };
  }

  Future<void> clearAll() => _storage.deleteAll();
}
