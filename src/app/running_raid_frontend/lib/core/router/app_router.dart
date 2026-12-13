import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/providers/auth_provider.dart';
import '../../features/auth/screens/login_screen.dart';
import '../../features/auth/screens/signup_screen.dart';
import '../../features/auth/screens/splash_screen.dart';
import '../../features/main_shell/home_welcome_screen.dart';
import '../../features/main_shell/main_tab_screen.dart';
import '../../features/mypage/models/mypage_summary.dart';
import '../../features/mypage/screens/mypage_screen.dart';
import '../../features/mypage/screens/run_detail_screen.dart';
import '../../features/raid/screens/raid_screen.dart';
import '../../features/running/screens/running_screen.dart';

class _RouterRefreshNotifier extends ChangeNotifier {
  void notify() => notifyListeners();
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier();
  ref.onDispose(refreshNotifier.dispose);

  ref.listen<bool>(
    authProvider.select((state) => state.isAuthenticated),
    (previous, next) {
      if (previous != next) {
        refreshNotifier.notify();
      }
    },
  );

  final router = GoRouter(
    initialLocation: '/splash',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final path = state.uri.path;
      final isSplash = path == '/splash';
      final isAuthRoute = path == '/login' || path == '/signup';
      final isAuthenticated = ref.read(authProvider).isAuthenticated;

      if (isSplash) return null;

      if (!isAuthenticated && !isAuthRoute) {
        return '/login';
      }
      if (isAuthenticated && isAuthRoute) {
        return '/home';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (_, _) => const SplashScreen(),
      ),
      GoRoute(
        path: '/login',
        builder: (_, _) => const LoginScreen(),
      ),
      GoRoute(
        path: '/signup',
        builder: (_, _) => const SignupScreen(),
      ),
      // 하단 네비게이션 바 없이 풀스크린으로 열리는 개인 러닝 지도 화면
      GoRoute(
        path: '/running',
        builder: (_, _) => const RunningScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return MainTabScreen(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (_, _) => const HomeWelcomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/raid',
                builder: (_, _) => const RaidScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/mypage',
                builder: (_, _) => const MyPageScreen(),
                routes: [
                  GoRoute(
                    path: 'run-detail',
                    builder: (context, state) {
                      final run = state.extra as RunRecordItem;
                      return RunDetailScreen(run: run);
                    },
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );

  ref.onDispose(router.dispose);
  return router;
});
