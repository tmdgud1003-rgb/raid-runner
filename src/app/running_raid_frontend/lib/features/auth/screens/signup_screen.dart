import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../providers/auth_provider.dart';

class SignupScreen extends ConsumerStatefulWidget {
  const SignupScreen({super.key});

  @override
  ConsumerState<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends ConsumerState<SignupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _nicknameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _passwordConfirmController = TextEditingController();

  bool _isCheckingEmail = false;
  bool _isEmailVerified = false;
  String? _emailCheckMessage;
  bool _isEmailAvailable = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _nicknameController.dispose();
    _passwordController.dispose();
    _passwordConfirmController.dispose();
    super.dispose();
  }

  /// 이메일 중복확인 실행
  Future<void> _handleCheckEmail() async {
    final email = _emailController.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() {
        _isEmailVerified = false;
        _isEmailAvailable = false;
        _emailCheckMessage = '올바른 이메일 형식을 먼저 입력해주세요.';
      });
      return;
    }

    setState(() {
      _isCheckingEmail = true;
      _emailCheckMessage = null;
    });

    try {
      final available =
          await ref.read(authProvider.notifier).checkEmailDuplicate(email);
      if (!mounted) return;
      setState(() {
        _isCheckingEmail = false;
        _isEmailVerified = available;
        _isEmailAvailable = available;
        _emailCheckMessage =
            available ? '사용 가능한 이메일입니다.' : '이미 사용 중인 이메일입니다.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isCheckingEmail = false;
        _isEmailVerified = false;
        _isEmailAvailable = false;
        _emailCheckMessage = '중복확인 서버 연결에 실패했습니다. 다시 시도해주세요.';
      });
    }
  }

  /// 실제 회원가입 요청 실행
  Future<void> _handleSignup() async {
    if (!_formKey.currentState!.validate()) return;

    if (!_isEmailVerified) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('이메일 중복확인을 먼저 완료해주세요!'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    final success = await ref.read(authProvider.notifier).signup(
          email: _emailController.text.trim(),
          password: _passwordController.text,
          nickname: _nicknameController.text.trim(),
        );

    if (!mounted) return;

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('회원가입이 완료되었습니다! 로그인해주세요.'),
          backgroundColor: Color(0xFF2E7D32),
        ),
      );
      context.go('/login');
    } else {
      final err = ref.read(authProvider).errorMessage ?? '회원가입에 실패했습니다.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(err),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);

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
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _AuthTopBrandHeader(),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        IconButton(
                          onPressed: () => context.go('/login'),
                          icon: const Icon(
                            Icons.arrow_back_ios_new_rounded,
                            size: 20,
                            color: Color(0xFF233024),
                          ),
                        ),
                        const Expanded(
                          child: Text(
                            '회원가입',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Color(0xFF233024),
                              fontWeight: FontWeight.w800,
                              fontSize: 21,
                            ),
                          ),
                        ),
                        const SizedBox(width: 44),
                      ],
                    ),
                    const SizedBox(height: 8),

                    Container(
                      padding: const EdgeInsets.fromLTRB(18, 22, 18, 22),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF6F1E4).withValues(alpha: 0.95),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: const Color(0xFFDAD4C4)),
                        boxShadow: [
                          BoxShadow(
                            color:
                                const Color(0xFF233024).withValues(alpha: 0.08),
                            blurRadius: 14,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            '러너 등록하기',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF233024),
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            '이메일 중복확인 후 러닝 챌린지에 참여하세요.',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: Color(0xFF6A736B),
                            ),
                          ),
                          const SizedBox(height: 18),

                          // 1. 이메일 입력 + 중복확인 버튼
                          const _FieldLabel('이메일'),
                          const SizedBox(height: 7),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: _buildCapsuleFormField(
                                  controller: _emailController,
                                  hintText: '이메일 주소',
                                  keyboardType: TextInputType.emailAddress,
                                  highlightVerified: _isEmailVerified,
                                  onChanged: (_) {
                                    if (_isEmailVerified ||
                                        _emailCheckMessage != null) {
                                      setState(() {
                                        _isEmailVerified = false;
                                        _emailCheckMessage = null;
                                      });
                                    }
                                  },
                                  validator: (value) {
                                    if (value == null || value.trim().isEmpty) {
                                      return '이메일을 입력해주세요.';
                                    }
                                    if (!value.contains('@')) {
                                      return '올바른 이메일 형식이 아닙니다.';
                                    }
                                    return null;
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                height: 48,
                                child: ElevatedButton(
                                  onPressed:
                                      _isCheckingEmail ? null : _handleCheckEmail,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: _isEmailVerified
                                        ? const Color(0xFF2E7D32)
                                        : const Color(0xFF7D9C7E),
                                    foregroundColor: Colors.white,
                                    elevation: 2,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(24),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 16),
                                  ),
                                  child: _isCheckingEmail
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : Text(
                                          _isEmailVerified ? '확인완료' : '중복확인',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 13,
                                          ),
                                        ),
                                ),
                              ),
                            ],
                          ),

                          if (_emailCheckMessage != null) ...[
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Icon(
                                  _isEmailAvailable
                                      ? Icons.check_circle
                                      : Icons.error,
                                  size: 15,
                                  color: _isEmailAvailable
                                      ? const Color(0xFF2E7D32)
                                      : Colors.redAccent,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  _emailCheckMessage!,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: _isEmailAvailable
                                        ? const Color(0xFF2E7D32)
                                        : Colors.redAccent,
                                  ),
                                ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 14),

                          // 2. 닉네임 입력
                          const _FieldLabel('닉네임'),
                          const SizedBox(height: 7),
                          _buildCapsuleFormField(
                            controller: _nicknameController,
                            hintText: '닉네임',
                            validator: (value) {
                              if (value == null || value.trim().length < 2) {
                                return '닉네임을 2자 이상 입력해주세요.';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 14),

                          // 3. 비밀번호 입력
                          const _FieldLabel('비밀번호'),
                          const SizedBox(height: 7),
                          _buildCapsuleFormField(
                            controller: _passwordController,
                            hintText: '비밀번호',
                            obscureText: _obscurePassword,
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                                color: const Color(0xFF7D887E),
                              ),
                              onPressed: () {
                                setState(
                                    () => _obscurePassword = !_obscurePassword);
                              },
                            ),
                            validator: (value) {
                              if (value == null || value.length < 6) {
                                return '비밀번호는 6자 이상 입력해주세요.';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 14),

                          // 4. 비밀번호 확인
                          const _FieldLabel('비밀번호 확인'),
                          const SizedBox(height: 7),
                          _buildCapsuleFormField(
                            controller: _passwordConfirmController,
                            hintText: '비밀번호 확인',
                            obscureText: _obscureConfirmPassword,
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscureConfirmPassword
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                                color: const Color(0xFF7D887E),
                              ),
                              onPressed: () {
                                setState(() => _obscureConfirmPassword =
                                    !_obscureConfirmPassword);
                              },
                            ),
                            validator: (value) {
                              if (value != _passwordController.text) {
                                return '비밀번호가 일치하지 않습니다.';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 22),

                          // 5. 회원가입 완료 버튼
                          SizedBox(
                            height: 52,
                            child: ElevatedButton(
                              onPressed:
                                  authState.isLoading ? null : _handleSignup,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF7D9C7E),
                                foregroundColor: Colors.white,
                                elevation: 3,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(26),
                                ),
                              ),
                              child: authState.isLoading
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Text(
                                      '회원가입 완료',
                                      style: TextStyle(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text(
                          '이미 계정이 있으신가요? ',
                          style: TextStyle(
                            fontSize: 13.5,
                            color: Color(0xFF4B554C),
                          ),
                        ),
                        GestureDetector(
                          onTap: () => context.go('/login'),
                          child: const Text(
                            '로그인',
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
          ),
        ],
      ),
    );
  }

  Widget _buildCapsuleFormField({
    required TextEditingController controller,
    required String hintText,
    bool obscureText = false,
    TextInputType? keyboardType,
    bool highlightVerified = false,
    ValueChanged<String>? onChanged,
    FormFieldValidator<String>? validator,
    Widget? suffixIcon,
  }) {
    final borderColor =
        highlightVerified ? const Color(0xFF2E7D32) : const Color(0xFFBAC3B6);

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFDFBF7),
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF233024).withValues(alpha: 0.06),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: TextFormField(
        controller: controller,
        obscureText: obscureText,
        keyboardType: keyboardType,
        onChanged: onChanged,
        validator: validator,
        style: const TextStyle(
          fontSize: 14.5,
          fontWeight: FontWeight.w600,
          color: Color(0xFF233024),
        ),
        decoration: InputDecoration(
          hintText: hintText,
          hintStyle: const TextStyle(
            fontSize: 14,
            color: Color(0xFF8A948B),
            fontWeight: FontWeight.w500,
          ),
          filled: true,
          fillColor: const Color(0xFFFDFBF7),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 14,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(26),
            borderSide: BorderSide(color: borderColor, width: 1.4),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(26),
            borderSide: BorderSide(
              color: borderColor,
              width: highlightVerified ? 1.8 : 1.4,
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(26),
            borderSide: BorderSide(
              color: borderColor,
              width: 1.8,
            ),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(26),
            borderSide: const BorderSide(color: Color(0xFFC62828), width: 1.4),
          ),
          focusedErrorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(26),
            borderSide: const BorderSide(color: Color(0xFFC62828), width: 1.8),
          ),
          suffixIcon: suffixIcon,
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  final String text;
  const _FieldLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w800,
        color: Color(0xFF3A473B),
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