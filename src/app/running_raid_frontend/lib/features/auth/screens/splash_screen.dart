import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../providers/auth_provider.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _runController;

  @override
  void initState() {
    super.initState();

    // 실시간으로 팔다리를 흔들며 뛰는 주기 애니메이션
    _runController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    )..repeat();

    _bootApp();
  }

  Future<void> _bootApp() async {
    final results = await Future.wait<dynamic>([
      Future.delayed(const Duration(milliseconds: 1200)),
      ref.read(authProvider.notifier).restoreSession(),
    ]);
    if (!mounted) return;
    final restored = results[1] == true;
    final isLoggedIn = restored || ref.read(authProvider).isAuthenticated;
    context.go(isLoggedIn ? '/home' : '/login');
  }

  @override
  void dispose() {
    _runController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.center,
            radius: 1.05,
            colors: [
              Color(0xFF232C32),
              Color(0xFF12171A),
            ],
          ),
        ),
        child: Center(
          child: Container(
            width: 128,
            height: 128,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: const Color(0xFFFF8A3D).withValues(alpha: 0.35),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFFF6D3B).withValues(alpha: 0.28),
                  blurRadius: 24,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFFFF8A3D),
                    Color(0xFFD84315),
                  ],
                ),
                border: Border.all(
                  color: const Color(0xFFFFCA4B),
                  width: 2.2,
                ),
              ),
              child: AnimatedBuilder(
                animation: _runController,
                builder: (context, child) {
                  return CustomPaint(
                    painter: _RunningRunnerPainter(
                      phase: _runController.value * math.pi * 2,
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RunningRunnerPainter extends CustomPainter {
  final double phase;

  _RunningRunnerPainter({required this.phase});

  @override
  void paint(Canvas canvas, Size size) {
    final double s = math.sin(phase);
    final double c = math.cos(phase);

    // 달릴 때 상하 반동
    final double bounceY = -s.abs() * (size.height * 0.045);
    final double cx = size.width * 0.50;
    final double cy = size.height * 0.52 + bounceY;

    final limbPaint = Paint()
      ..color = Colors.white
      ..strokeWidth = size.width * 0.062
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    final backLimbPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.72)
      ..strokeWidth = size.width * 0.056
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    final headPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    final shoulder = Offset(cx + size.width * 0.03, cy - size.height * 0.11);
    final hip = Offset(cx - size.width * 0.03, cy + size.height * 0.08);

    // 뒷팔
    final backArmSwing = -s * 0.85;
    final backElbow = Offset(
      shoulder.dx + math.sin(backArmSwing) * size.width * 0.12,
      shoulder.dy + math.cos(backArmSwing) * size.width * 0.12,
    );
    final backHand = Offset(
      backElbow.dx + math.sin(backArmSwing + 0.7) * size.width * 0.10,
      backElbow.dy + math.cos(backArmSwing + 0.7) * size.width * 0.10,
    );
    canvas.drawLine(shoulder, backElbow, backLimbPaint);
    canvas.drawLine(backElbow, backHand, backLimbPaint);

    // 뒷다리
    final backLegAngle = -s * 0.8;
    final backKnee = Offset(
      hip.dx + math.sin(backLegAngle) * size.width * 0.13,
      hip.dy + math.cos(backLegAngle) * size.width * 0.13,
    );
    final backFoot = Offset(
      backKnee.dx + math.sin(backLegAngle - 0.55) * size.width * 0.12,
      backKnee.dy + math.cos(backLegAngle - 0.55) * size.width * 0.12,
    );
    canvas.drawLine(hip, backKnee, backLimbPaint);
    canvas.drawLine(backKnee, backFoot, backLimbPaint);

    // 몸통 + 머리
    canvas.drawLine(hip, shoulder, limbPaint);
    final headCenter = Offset(
      shoulder.dx + size.width * 0.045 + c * size.width * 0.01,
      shoulder.dy - size.height * 0.11,
    );
    canvas.drawCircle(headCenter, size.width * 0.072, headPaint);

    // 앞다리
    final frontLegAngle = s * 0.85;
    final frontKnee = Offset(
      hip.dx + math.sin(frontLegAngle) * size.width * 0.13,
      hip.dy + math.cos(frontLegAngle) * size.width * 0.13,
    );
    final frontFoot = Offset(
      frontKnee.dx + math.sin(frontLegAngle - 0.65) * size.width * 0.12,
      frontKnee.dy + math.cos(frontLegAngle - 0.65) * size.width * 0.12,
    );
    canvas.drawLine(hip, frontKnee, limbPaint);
    canvas.drawLine(frontKnee, frontFoot, limbPaint);

    // 앞팔
    final frontArmSwing = s * 0.85;
    final frontElbow = Offset(
      shoulder.dx + math.sin(frontArmSwing) * size.width * 0.12,
      shoulder.dy + math.cos(frontArmSwing) * size.width * 0.12,
    );
    final frontHand = Offset(
      frontElbow.dx + math.sin(frontArmSwing + 0.75) * size.width * 0.10,
      frontElbow.dy + math.cos(frontArmSwing + 0.75) * size.width * 0.10,
    );
    canvas.drawLine(shoulder, frontElbow, limbPaint);
    canvas.drawLine(frontElbow, frontHand, limbPaint);
  }

  @override
  bool shouldRepaint(covariant _RunningRunnerPainter oldDelegate) {
    return oldDelegate.phase != phase;
  }
}