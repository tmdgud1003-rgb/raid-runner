import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../providers/auth_provider.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _emailCtrl = TextEditingController();
  final _pwCtrl = TextEditingController();
  bool _obscurePw = true;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _pwCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    final email = _emailCtrl.text.trim();
    final pw = _pwCtrl.text.trim();
    if (email.isEmpty || pw.isEmpty) return;

    final success = await ref.read(authProvider.notifier).login(email, pw);
    if (!mounted) return;

    final authState = ref.read(authProvider);
    if (authState.isAccountLocked) {
      showDialog(
        context: context,
        builder: (_) => AlertDialog(
          backgroundColor: const Color(0xFFF6F1E4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text(
            '계정 잠금 안내',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: Color(0xFF233024),
            ),
          ),
          content: const Text(
            '비밀번호 5회 연속 오류로 계정이 일시 잠금 처리되었습니다.',
            style: TextStyle(color: Color(0xFF3A473B)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text(
                '확인',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF5D8A5E),
                ),
              ),
            ),
          ],
        ),
      );
    } else if (success) {
      context.go('/home');
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);
    final isDisabled = authState.isLoading || authState.isAccountLocked;

    return Scaffold(
      backgroundColor: const Color(0xFFF3EFE3),
      body: Stack(
        children: [
          const Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(painter: _TrailMapBackgroundPainter()),
            ),
          ),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _AuthTopBrandHeader(),
                  const SizedBox(height: 14),
                  const Text(
                    '로그인',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF233024),
                    ),
                  ),
                  const SizedBox(height: 16),

                  Container(
                    height: 220,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color(0xFFC4E5D2),
                          Color(0xFFD9EECE),
                          Color(0xFFEDF4C4),
                        ],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF233024)
                              .withValues(alpha: 0.08),
                          blurRadius: 14,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Stack(
                      children: [
                        const Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.directions_run_rounded,
                                size: 54,
                                color: Color(0xFF3E5C3E),
                              ),
                              SizedBox(height: 8),
                              Text(
                                'RUN RAID',
                                style: TextStyle(
                                  fontSize: 27,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFF283A28),
                                  letterSpacing: 0.8,
                                ),
                              ),
                              SizedBox(height: 4),
                              Text(
                                '함께 달리고 보스를 토벌하세요',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF4B604B),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Positioned(
                          right: 0,
                          top: 0,
                          child: Column(
                            children: [
                              Container(
                                width: 11,
                                height: 11,
                                decoration: const BoxDecoration(
                                  color: Color(0xFF7FD8A6),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Container(
                                width: 11,
                                height: 11,
                                decoration: const BoxDecoration(
                                  color: Color(0xFFA7B3A8),
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),

                  _buildCapsuleField(
                    controller: _emailCtrl,
                    hintText: '이메일 (관리자 테스트: admin@runraid.com)',
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 14),
                  _buildCapsuleField(
                    controller: _pwCtrl,
                    hintText: '비밀번호',
                    obscureText: _obscurePw,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => isDisabled ? null : _handleLogin(),
                    suffixIcon: IconButton(
                      onPressed: () => setState(() => _obscurePw = !_obscurePw),
                      icon: Icon(
                        _obscurePw
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        color: const Color(0xFF7D887E),
                      ),
                    ),
                  ),

                  if (authState.errorMessage != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFEBEE),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFEF9A9A)),
                      ),
                      child: Text(
                        authState.errorMessage!,
                        style: const TextStyle(
                          color: Color(0xFFC62828),
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 22),

                  GestureDetector(
                    onTap: isDisabled ? null : _handleLogin,
                    child: Container(
                      height: 54,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(27),
                        gradient: authState.isAccountLocked
                            ? const LinearGradient(
                                colors: [Color(0xFFBDBDBD), Color(0xFF9E9E9E)],
                              )
                            : const LinearGradient(
                                begin: Alignment.centerLeft,
                                end: Alignment.centerRight,
                                colors: [
                                  Color(0xFFD9EB9E),
                                  Color(0xFFA8CA9E),
                                  Color(0xFF7DA486),
                                ],
                              ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF4A6B4C)
                                .withValues(alpha: 0.22),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Center(
                        child: authState.isLoading
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                authState.isAccountLocked ? '잠금' : '로그인 시작',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                  color: Colors.white,
                                  letterSpacing: 0.4,
                                ),
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text(
                        '계정이 없으신가요? ',
                        style: TextStyle(
                          fontSize: 13.5,
                          color: Color(0xFF4B554C),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => context.push('/signup'),
                        child: const Text(
                          '회원가입',
                          style: TextStyle(
                            fontSize: 13.5,
                            color: Color(0xFF5D8A5E),
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCapsuleField({
    required TextEditingController controller,
    required String hintText,
    bool obscureText = false,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
    ValueChanged<String>? onSubmitted,
    Widget? suffixIcon,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFDFBF7),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: const Color(0xFFBAC3B6), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF233024).withValues(alpha: 0.08),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: TextField(
        controller: controller,
        obscureText: obscureText,
        keyboardType: keyboardType,
        textInputAction: textInputAction,
        onSubmitted: onSubmitted,
        cursorColor: Colors.white,
        style: const TextStyle(
          fontSize: 14.5,
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
        decoration: InputDecoration(
          hintText: hintText,
          hintStyle: const TextStyle(
            fontSize: 13.5,
            color: Color(0xFF8A948B),
            fontWeight: FontWeight.w500,
          ),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 15,
          ),
          suffixIcon: suffixIcon,
        ),
      ),
    );
  }
}

class _AuthTopBrandHeader extends StatelessWidget {
  const _AuthTopBrandHeader();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        const SizedBox(width: 24),
        const Text(
          'RUN RAID',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w900,
            color: Color(0xFF3A5A3C),
            letterSpacing: 0.6,
          ),
        ),
        Column(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0xFF7FD8A6),
              ),
            ),
            const SizedBox(height: 5),
            Container(
              width: 10,
              height: 10,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0xFFA7B3A8),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _TrailMapBackgroundPainter extends CustomPainter {
  const _TrailMapBackgroundPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final contourPaint = Paint()
      ..color = const Color(0xFFD8D2C2).withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;

    for (int i = 0; i < 6; i++) {
      final yBase = size.height * (0.15 + i * 0.16);
      final path = Path()..moveTo(0, yBase);
      for (double x = 0; x <= size.width; x += 40) {
        final y = yBase + math.sin(x * 0.015 + i) * 24;
        path.lineTo(x, y);
      }
      canvas.drawPath(path, contourPaint);
    }

    final printPaint = Paint()
      ..color = const Color(0xFFC9C2B0).withValues(alpha: 0.45)
      ..style = PaintingStyle.fill;

    final spots = [
      Offset(size.width * 0.84, size.height * 0.34),
      Offset(size.width * 0.88, size.height * 0.38),
      Offset(size.width * 0.14, size.height * 0.72),
      Offset(size.width * 0.18, size.height * 0.76),
    ];

    for (final pt in spots) {
      canvas.drawOval(
        Rect.fromCenter(center: pt, width: 11, height: 18),
        printPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
