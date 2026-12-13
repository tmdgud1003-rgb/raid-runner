import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/storage/secure_storage.dart';

class UserModel {
  final String id;
  final String email;
  final String nickname;
  final bool isAdmin;

  UserModel({
    required this.id,
    required this.email,
    required this.nickname,
    this.isAdmin = false,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    final email = (json['email'] ?? '').toString();
    final role = (json['role'] ?? '').toString().toUpperCase();
    final fallbackName = email.contains('@') ? email.split('@').first : '러너';
    final rawNickname = (json['nickname'] ?? json['name'] ?? '').toString().trim();
    return UserModel(
      id: (json['id'] ?? json['userId'] ?? '').toString(),
      email: email,
      nickname: rawNickname.isNotEmpty ? rawNickname : fallbackName,
      isAdmin: json['isAdmin'] == true ||
          json['is_admin'] == true ||
          role == 'ADMIN',
    );
  }
}

class AuthState {
  final bool isLoading;
  final UserModel? user;
  final String? token;
  final String? errorMessage;
  final int failedAttempts;
  final bool isAccountLocked;

  const AuthState({
    this.isLoading = false,
    this.user,
    this.token,
    this.errorMessage,
    this.failedAttempts = 0,
    this.isAccountLocked = false,
  });

  bool get isAuthenticated => user != null && token != null && token!.isNotEmpty;

  AuthState copyWith({
    bool? isLoading,
    UserModel? user,
    bool clearUser = false,
    String? token,
    bool clearToken = false,
    String? errorMessage,
    int? failedAttempts,
    bool? isAccountLocked,
  }) {
    return AuthState(
      isLoading: isLoading ?? this.isLoading,
      user: clearUser ? null : (user ?? this.user),
      token: clearToken ? null : (token ?? this.token),
      errorMessage: errorMessage,
      failedAttempts: failedAttempts ?? this.failedAttempts,
      isAccountLocked: isAccountLocked ?? this.isAccountLocked,
    );
  }
}

class AuthNotifier extends Notifier<AuthState> {
  @override
  AuthState build() {
    return const AuthState();
  }

  SecureStorageService get _storage => ref.read(secureStorageProvider);

  Dio get _dio => Dio(
        BaseOptions(
          baseUrl: ApiConstants.baseUrl,
          connectTimeout: const Duration(seconds: 30),
          receiveTimeout: const Duration(seconds: 30),
          headers: {'Content-Type': 'application/json'},
        ),
      );

  /// 앱 시작 시 저장된 로그인 세션 복원
  Future<bool> restoreSession() async {
    if (state.isAuthenticated) {
      return true;
    }
    try {
      final session = await _storage.getAuthSession();
      final token = session['token'];
      final userId = session['userId'];
      if (token == null || token.isEmpty || userId == null || userId.isEmpty) {
        return false;
      }

      var restoredUser = UserModel(
        id: userId,
        email: session['email'] ?? '',
        nickname: (session['nickname']?.isNotEmpty == true)
            ? session['nickname']!
            : '러너',
        isAdmin: (session['role'] ?? '').toUpperCase() == 'ADMIN',
      );

      try {
        final response = await _dio.get(
          ApiConstants.mypageSummary,
          options: Options(headers: {'Authorization': 'Bearer $token'}),
        );
        final data = response.data;
        if (data is Map && data['user'] is Map) {
          restoredUser = UserModel.fromJson(
            Map<String, dynamic>.from(data['user'] as Map),
          );
          await _storage.saveAuthSession(
            token: token,
            userId: restoredUser.id,
            email: restoredUser.email,
            nickname: restoredUser.nickname,
            role: restoredUser.isAdmin ? 'ADMIN' : 'USER',
          );
        }
      } on DioException catch (e) {
        if (e.response?.statusCode == 401) {
          await _storage.clearAll();
          state = const AuthState();
          return false;
        }
      }

      state = state.copyWith(
        isLoading: false,
        user: restoredUser,
        token: token,
        failedAttempts: 0,
        isAccountLocked: false,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 1. 이메일 중복 확인 (/api/auth/check-email)
  Future<bool> checkEmailDuplicate(String email) async {
    try {
      final response = await _dio.post(
        ApiConstants.checkEmail,
        data: {'email': email.trim()},
      );

      final data = response.data;
      if (data is Map<String, dynamic>) {
        if (data.containsKey('available')) return data['available'] == true;
        if (data.containsKey('isAvailable')) return data['isAvailable'] == true;
        if (data.containsKey('exists')) return data['exists'] == false;
      }
      return response.statusCode == 200;
    } on DioException catch (e) {
      if (e.response?.statusCode == 409) {
        return false;
      }
      rethrow;
    }
  }

  /// 2. 회원가입 (/api/auth/register)
  Future<bool> signup({
    required String email,
    required String password,
    required String nickname,
  }) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      await _dio.post(
        ApiConstants.signup,
        data: {
          'email': email.trim(),
          'password': password,
          'nickname': nickname.trim(),
        },
      );

      // 회원가입 완료 후 로그인 화면에서 정식 JWT를 발급받도록 인증 상태는 비워둠
      state = state.copyWith(isLoading: false, errorMessage: null);
      return true;
    } on DioException catch (e) {
      final serverMsg = e.response?.data is Map
          ? (e.response?.data['message'] ?? e.response?.data['error'])
          : null;
      state = state.copyWith(
        isLoading: false,
        errorMessage: serverMsg?.toString() ??
            '회원가입 실패 (${e.response?.statusCode ?? '서버 연결 오류'})',
      );
      return false;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: '오류가 발생했습니다: $e',
      );
      return false;
    }
  }

  /// 3. 로그인 (/api/auth/login)
  Future<bool> login(String email, String password) async {
    if (state.isAccountLocked) return false;

    final cleanEmail = email.trim();
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final response = await _dio.post(
        ApiConstants.login,
        data: {
          'email': cleanEmail,
          'password': password,
        },
      );

      final data = response.data;
      UserModel? loggedInUser;
      String? token;

      if (data is Map) {
        final map = Map<String, dynamic>.from(data);
        token = (map['token'] ?? map['accessToken'] ?? map['access_token'])
            ?.toString();
        final userJson = map['user'] ?? map['data'];
        if (userJson is Map) {
          loggedInUser = UserModel.fromJson(
            Map<String, dynamic>.from(userJson),
          );
        }
      }

      if (token == null || token.isEmpty || loggedInUser == null) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: '서버 로그인 응답 형식이 올바르지 않습니다.',
        );
        return false;
      }

      try {
        await _storage.saveAuthSession(
          token: token,
          userId: loggedInUser.id,
          email: loggedInUser.email,
          nickname: loggedInUser.nickname,
          role: loggedInUser.isAdmin ? 'ADMIN' : 'USER',
        );
      } catch (_) {
        // 기기 보안 저장소 오류 시에도 메모리 세션으로 로그인 진행
      }

      state = state.copyWith(
        isLoading: false,
        user: loggedInUser,
        token: token,
        failedAttempts: 0,
        isAccountLocked: false,
      );
      return true;
    } on DioException catch (e) {
      final statusCode = e.response?.statusCode;
      final resData = e.response?.data;
      final isConnectionIssue = statusCode == null;
      final serverFailCount = resData is Map && resData['failCount'] is num
          ? (resData['failCount'] as num).toInt()
          : null;
      final nextAttempts = isConnectionIssue
          ? state.failedAttempts
          : (serverFailCount ?? (state.failedAttempts + 1));
      final locked =
          statusCode == 403 || statusCode == 423 || nextAttempts >= 5;
      final serverMsg = resData is Map
          ? (resData['message'] ?? resData['error'])
          : null;

      state = state.copyWith(
        isLoading: false,
        failedAttempts: nextAttempts,
        isAccountLocked: locked,
        errorMessage: isConnectionIssue
            ? '서버에 연결할 수 없습니다. 네트워크 또는 서버 주소를 확인해 주세요.'
            : (serverMsg?.toString() ??
                '로그인 실패 ($statusCode) ($nextAttempts/5)'),
      );
      return false;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: '로그인 처리 중 오류가 발생했습니다: $e',
      );
      return false;
    }
  }

  /// 4. 로그아웃
  Future<void> logout() async {
    await _storage.clearAll();
    state = const AuthState();
  }
}

final authProvider = NotifierProvider<AuthNotifier, AuthState>(AuthNotifier.new);
