class ApiConstants {
  // 같은 PC에서 백엔드 서버를 실행 중일 때는 localhost:3000 사용
  // (팀원 PC 서버에 붙을 때는 http://192.168.114.126:3000 으로 변경)
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:3000',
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
