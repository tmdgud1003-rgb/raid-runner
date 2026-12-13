class ApiConstants {
  // 배포된 Render 백엔드 기본 주소 (로컬 테스트 시 --dart-define=API_BASE_URL=http://localhost:3000 사용)
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://running-raid-api.onrender.com',
  );
  static const String socketUrl = String.fromEnvironment(
    'SOCKET_URL',
    defaultValue: baseUrl,
  );

  static const String health = '/api/health';

  // Auth (백엔드 실제 API 경로 반영)
  static const String checkEmail = '/api/auth/check-email';
  static const String signup = '/api/auth/register';
  static const String login = '/api/auth/login';

  // MyPage
  static const String mypageSummary = '/api/mypage/summary';
  static const String mypageRecords = '/api/mypage/records';
  static const String mypageAccount = '/api/mypage/account';
  static const String attendance = '/api/mypage/attendance';
  static const String profileImage = '/api/mypage/profile-image';
  static const String recentRuns = '/api/runs/recent';
  static const String runs = '/api/runs';

  // Raid
  static const String raids = '/api/raids';
  static const String adminRaids = '/api/admin/raids';
  static String raidParticipants(String raidId) => '/api/raids/$raidId/participants';
  static String raidFinish(String raidId) => '/api/raids/$raidId/finish';
  static String raidAbandonPenalty(String raidId) => '/api/raids/$raidId/abandon-penalty';
}
