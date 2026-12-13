import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/network/dio_client.dart';

typedef JsonMap = Map<String, dynamic>;

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(ref.watch(dioProvider));
});

class AuthException implements Exception {
  final String message;
  final int? failCount;
  final bool isLocked;

  AuthException(this.message, {this.failCount, this.isLocked = false});
}

class AuthRepository {
  final Dio _dio;
  AuthRepository(this._dio);

  Future<bool> checkEmailDuplicate(String email) async {
    try {
      final res = await _dio.post(
        ApiConstants.checkEmail,
        data: {'email': email.trim()},
      );
      return res.data['available'] as bool? ?? false;
    } on DioException catch (e) {
      final data = e.response?.data;
      final msg = data is Map ? (data['message'] ?? data['error']) : null;
      throw AuthException(msg?.toString() ?? '이메일 확인에 실패했습니다.');
    }
  }

  Future<void> signup({
    required String email,
    required String password,
    required String nickname,
  }) async {
    try {
      await _dio.post(
        ApiConstants.signup,
        data: {
          'email': email.trim(),
          'password': password,
          'nickname': nickname.trim(),
        },
      );
    } on DioException catch (e) {
      final data = e.response?.data;
      final msg = data is Map ? (data['message'] ?? data['error']) : null;
      throw AuthException(msg?.toString() ?? '회원가입에 실패했습니다.');
    }
  }

  Future<JsonMap> login({
    required String email,
    required String password,
  }) async {
    try {
      final res = await _dio.post(
        ApiConstants.login,
        data: {'email': email.trim(), 'password': password},
      );
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      final data = e.response?.data;
      final statusCode = e.response?.statusCode;
      final failCount = data is Map && data['failCount'] is num
          ? (data['failCount'] as num).toInt()
          : null;
      final isLocked = statusCode == 403 ||
          statusCode == 423 ||
          (failCount != null && failCount >= 5);
      final msg = data is Map ? (data['message'] ?? data['error']) : null;

      throw AuthException(
        msg?.toString() ?? '로그인에 실패했습니다.',
        failCount: failCount,
        isLocked: isLocked,
      );
    }
  }
}
