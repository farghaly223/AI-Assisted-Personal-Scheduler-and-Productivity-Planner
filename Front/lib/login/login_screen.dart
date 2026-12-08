import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../register/register_screen.dart';
import '../otp/otp_screen.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';

// ─────────────────────────────────────────────
//  LoginScreen
// ─────────────────────────────────────────────
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.authService, this.onAuthenticated});

  final AuthService? authService;
  final ValueChanged<AuthResult>? onAuthenticated;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  late final AuthService _authService = widget.authService ?? AuthService(
    baseUrl: 'http://10.0.2.2:8000/api/v1',
  );

  bool _obscurePassword = true;
  bool _rememberMe = false;
  bool _submittedOnce = false;
  bool _isSubmitting = false;

  static final RegExp _emailRegex = RegExp(
    r'^[\w\.-]+@([\w-]+\.)+[\w-]{2,}$',
  );

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  String? _validateEmail(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Please enter your email address';
    }
    if (!_emailRegex.hasMatch(trimmed)) {
      return 'Please enter a valid email address';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Please enter your password';
    }
    return null;
  }

  Future<void> _handleSignIn() async {
    setState(() => _submittedOnce = true);
    if (!(_formKey.currentState?.validate() ?? false) || _isSubmitting) {
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() => _isSubmitting = true);

    final result = await _authService.login(
      email: _emailController.text,
      password: _passwordController.text,
    );

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(result.message)),
    );

    if (result.hasSession) widget.onAuthenticated?.call(result);
  }

  void _resumeVerification() {
    final email = _emailController.text.trim();
    final error = _validateEmail(email);
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => OtpScreen(
        email: email,
        authService: _authService,
        onAuthenticated: widget.onAuthenticated,
        skipInitialResendCooldown: true,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.softBackground,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(context),
              _buildForm(context),
            ],
          ),
        ),
      ),
    );
  }

  // ── Top Header Section (#172B4D with 24px rounded bottom) ──
  Widget _buildHeader(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.deepNavy,
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(AppRadii.headerBottom),
          bottomRight: Radius.circular(AppRadii.headerBottom),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Teal rounded badge + DAYLA wordmark
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.teal,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Center(
                  child: _TrendBadgeIcon(),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                'DAYLA',
                style: GoogleFonts.sora(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.white,
                  letterSpacing: 1.2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          // Bold Sora Headline
          Text(
            'Make Every Day\nCount.',
            style: GoogleFonts.sora(
              fontSize: 32,
              fontWeight: FontWeight.w700,
              color: AppColors.white,
              height: 1.18,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 12),
          // Inter Subtitle
          Text(
            'Your time, energy, and goals — finally working\ntogether.',
            style: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w400,
              color: AppColors.textOnNavy,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 16),
          // Timeline Graphic
          const _TimelineGraphic(),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  // ── Lower Form Area (#F5F7FA background, 12px inputs) ──
  Widget _buildForm(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
      child: Form(
        key: _formKey,
        autovalidateMode: _submittedOnce
            ? AutovalidateMode.onUserInteraction
            : AutovalidateMode.disabled,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Email Field
            Text(
              'Email',
              style: GoogleFonts.inter(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.deepNavy,
              ),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              style: GoogleFonts.inter(
                fontSize: 15,
                color: AppColors.deepNavy,
              ),
              decoration: const InputDecoration(),
              validator: _validateEmail,
            ),

            const SizedBox(height: 16),

            // Password Field
            Text(
              'Password',
              style: GoogleFonts.inter(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.deepNavy,
              ),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _passwordController,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _handleSignIn(),
              style: GoogleFonts.inter(
                fontSize: 15,
                color: AppColors.deepNavy,
              ),
              decoration: InputDecoration(
                suffixIcon: IconButton(
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    color: AppColors.mutedText,
                    size: 20,
                  ),
                ),
              ),
              validator: _validatePassword,
            ),

            const SizedBox(height: 14),

            // Remember me checkbox + Forgot password? link
            Row(
              children: [
                SizedBox(
                  width: 22,
                  height: 22,
                  child: Checkbox(
                    value: _rememberMe,
                    onChanged: (val) =>
                        setState(() => _rememberMe = val ?? false),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Remember me',
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w400,
                    color: AppColors.deepNavy,
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () {},
                  child: Text(
                    'Forgot password?',
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.darkTeal,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 24),

            // Primary Sign In Button (#1F7A71)
            ElevatedButton(
              onPressed: _isSubmitting ? null : _handleSignIn,
              child: _isSubmitting
                  ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: AppColors.white,
                ),
              )
                  : Text(
                'Sign In',
                style: GoogleFonts.inter(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppColors.white,
                ),
              ),
            ),

            TextButton(
              onPressed: _isSubmitting ? null : _resumeVerification,
              child: const Text('Verify email'),
            ),

            // 'or' Divider (#D8DFEA)
            Row(
              children: [
                const Expanded(
                  child: Divider(color: AppColors.divider, thickness: 1),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    'or',
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w400,
                      color: AppColors.mutedText,
                    ),
                  ),
                ),
                const Expanded(
                  child: Divider(color: AppColors.divider, thickness: 1),
                ),
              ],
            ),

            const SizedBox(height: 20),

            // Continue with Google Button
            OutlinedButton(
              onPressed: () {},
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const _GoogleMark(),
                  const SizedBox(width: 12),
                  Text(
                    'Continue with Google',
                    style: GoogleFonts.inter(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.deepNavy,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 28),

            // Bottom Navigation to RegisterScreen
            Center(
              child: Text.rich(
                TextSpan(
                  text: 'New to DAYLA? ',
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w400,
                    color: AppColors.mutedText,
                  ),
                  children: [
                    WidgetSpan(
                      alignment: PlaceholderAlignment.baseline,
                      baseline: TextBaseline.alphabetic,
                      child: GestureDetector(
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => RegisterScreen(
                                authService: _authService,
                                onAuthenticated: widget.onAuthenticated,
                              ),
                            ),
                          );
                        },
                        child: Text(
                          'Create an account',
                          style: GoogleFonts.inter(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.darkTeal,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
//  Trend Icon inside Badge (Rising curve + gold dot)
// ─────────────────────────────────────────────
class _TrendBadgeIcon extends StatelessWidget {
  const _TrendBadgeIcon();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(22, 22),
      painter: _TrendBadgePainter(),
    );
  }
}

class _TrendBadgePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final curvePaint = Paint()
      ..color = AppColors.white
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final path = Path()
      ..moveTo(size.width * 0.16, size.height * 0.82)
      ..cubicTo(
        size.width * 0.38,
        size.height * 0.78,
        size.width * 0.46,
        size.height * 0.40,
        size.width * 0.78,
        size.height * 0.26,
      );

    canvas.drawPath(path, curvePaint);

    final dotPaint = Paint()
      ..color = AppColors.warmAmber
      ..style = PaintingStyle.fill;
    canvas.drawCircle(
      Offset(size.width * 0.82, size.height * 0.22),
      2.8,
      dotPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ─────────────────────────────────────────────
//  Timeline Graphic (08:00 Lecture, 10:00 Study, You are here)
// ─────────────────────────────────────────────
class _TimelineGraphic extends StatelessWidget {
  const _TimelineGraphic();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 124,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final h = constraints.maxHeight;

          final p1 = Offset(w * 0.08, h * 0.76);
          final p2 = Offset(w * 0.44, h * 0.62);
          final p3 = Offset(w * 0.78, h * 0.32);
          final p4 = Offset(w * 0.96, h * 0.16);

          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _TimelineCanvasPainter(
                    p1: p1,
                    p2: p2,
                    p3: p3,
                    p4: p4,
                  ),
                ),
              ),
              Positioned(
                left: p1.dx - 40,
                top: p1.dy - 5,
                child: SizedBox(
                  width: 80,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildNode(AppColors.teal, 10),
                      const SizedBox(height: 6),
                      Text(
                        '08:00 Lecture',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: AppColors.textOnNavy,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: p2.dx - 35,
                top: p2.dy - 5,
                child: SizedBox(
                  width: 70,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildNode(AppColors.teal, 10),
                      const SizedBox(height: 6),
                      Text(
                        '10:00 Study',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: AppColors.textOnNavy,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: p3.dx - 45,
                top: p3.dy - 34,
                child: SizedBox(
                  width: 90,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'You are here',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textOnNavy,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: AppColors.warmAmber.withOpacity(0.35),
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: Container(
                            width: 14,
                            height: 14,
                            decoration: const BoxDecoration(
                              color: AppColors.warmAmber,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildNode(Color color, double size) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(
          color: AppColors.deepNavy,
          width: 1.5,
        ),
      ),
    );
  }
}

class _TimelineCanvasPainter extends CustomPainter {
  final Offset p1;
  final Offset p2;
  final Offset p3;
  final Offset p4;

  const _TimelineCanvasPainter({
    required this.p1,
    required this.p2,
    required this.p3,
    required this.p4,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final ringPaint = Paint()
      ..color = AppColors.teal.withOpacity(0.18)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(p3, size.width * 0.35, ringPaint);

    final path = Path()..moveTo(p1.dx, p1.dy);

    final cp1x = (p1.dx + p2.dx) / 2;
    path.cubicTo(cp1x, p1.dy, cp1x, p2.dy, p2.dx, p2.dy);

    final cp2x = (p2.dx + p3.dx) / 2;
    path.cubicTo(cp2x, p2.dy, cp2x, p3.dy, p3.dx, p3.dy);

    final linePaint = Paint()
      ..color = AppColors.teal
      ..strokeWidth = 2.8
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.drawPath(path, linePaint);

    final dottedPaint = Paint()
      ..color = AppColors.teal.withOpacity(0.85)
      ..strokeWidth = 2.8
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    _drawDottedCurve(canvas, p3, p4, dottedPaint);

    final terminusPaint = Paint()
      ..color = AppColors.textOnNavy.withOpacity(0.65)
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;
    canvas.drawArc(
      Rect.fromCircle(center: p4, radius: 6),
      0.4,
      5.2,
      false,
      terminusPaint,
    );
  }

  void _drawDottedCurve(Canvas canvas, Offset start, Offset end, Paint paint) {
    final dx = end.dx - start.dx;
    final dy = end.dy - start.dy;
    final distance = math.sqrt(dx * dx + dy * dy);
    final count = (distance / 8).floor();

    for (int i = 0; i <= count; i++) {
      final t = i / count;
      final x = start.dx + dx * t;
      final y = start.dy + dy * t - math.sin(t * math.pi) * 6;
      canvas.drawCircle(Offset(x, y), 1.5, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _TimelineCanvasPainter oldDelegate) =>
      p1 != oldDelegate.p1 ||
          p2 != oldDelegate.p2 ||
          p3 != oldDelegate.p3 ||
          p4 != oldDelegate.p4;
}

// ─────────────────────────────────────────────
//  Google 'G' mark
// ─────────────────────────────────────────────
class _GoogleMark extends StatelessWidget {
  const _GoogleMark();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.inputBorder, width: 1.5),
      ),
      alignment: Alignment.center,
      child: Text(
        'G',
        style: GoogleFonts.inter(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: AppColors.deepNavy,
        ),
      ),
    );
  }
}
