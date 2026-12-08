import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../login/login_screen.dart';
import '../services/auth_service.dart';

/// Callback invoked when the user submits a 6-digit verification code.
typedef OtpVerifyCallback =
    Future<({bool success, String message})> Function(String code);

/// Callback invoked when the user requests a new verification code.
typedef OtpResendCallback =
    Future<({bool success, String message})> Function();

// ─────────────────────────────────────────────
//  DAYLA Design Tokens (standalone copy)
// ─────────────────────────────────────────────
abstract final class _OtpColors {
  static const Color deepNavy = Color(0xFF172B4D);
  static const Color darkTeal = Color(0xFF1F7A71);
  static const Color teal = Color(0xFF2D9C91);
  static const Color softBackground = Color(0xFFF5F7FA);
  static const Color white = Color(0xFFFFFFFF);
  static const Color mutedText = Color(0xFF5A6B85);
  static const Color textOnNavy = Color(0xFFC8D2E6);
  static const Color boxBorder = Color(0xFFBDC7D6);
  static const Color warmAmber = Color(0xFFF2B866);
  static const Color lightMint = Color(0xFFE8F5F2);
  static const Color softCoral = Color(0xFFD85C63);
  static const Color coralTint = Color(0xFFFBE4E5);
  static const Color coralDark = Color(0xFF7A262C);
}

// ─────────────────────────────────────────────
//  OtpScreen
// ─────────────────────────────────────────────
class OtpScreen extends StatefulWidget {
  const OtpScreen({
    super.key,
    required this.email,
    this.authService,
    this.onVerify,
    this.onResend,
    this.onChangeEmail,
    this.onBack,
    this.onVerified,
    this.onAuthenticated,
    this.codeExpirationDuration = const Duration(minutes: 5),
    this.resendCooldownDuration = const Duration(seconds: 45),
    this.skipInitialResendCooldown = false,
  });

  /// Email address to which the 6-digit verification code was sent.
  final String email;

  /// Optional auth service instance used when [onVerify] or [onResend]
  /// callbacks are not provided.
  final AuthService? authService;

  /// Called when the user taps Verify with a valid 6-digit code.
  final OtpVerifyCallback? onVerify;

  /// Called when the user taps Resend after the cooldown completes.
  final OtpResendCallback? onResend;

  /// Called when the user taps "Change email address".
  /// Defaults to [Navigator.maybePop] when omitted.
  final VoidCallback? onChangeEmail;

  /// Called when the user taps the top-left back button.
  /// Defaults to [Navigator.maybePop] when omitted.
  final VoidCallback? onBack;

  /// Optional hook invoked after [onVerify] returns `success: true`.
  final VoidCallback? onVerified;
  final ValueChanged<AuthResult>? onAuthenticated;

  /// Total lifetime of the issued OTP code.
  final Duration codeExpirationDuration;

  /// Wait duration before the user can trigger a resend.
  final Duration resendCooldownDuration;
  final bool skipInitialResendCooldown;

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  static const int _otpLength = 6;

  late final AuthService _authService;
  late final List<TextEditingController> _controllers;
  late final List<FocusNode> _focusNodes;
  late final List<String> _previousValues;

  Timer? _expiryTimer;
  Timer? _resendTimer;

  late int _expiryRemainingSeconds;
  late int _resendRemainingSeconds;

  bool _isVerifying = false;
  bool _isResending = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _authService =
        widget.authService ??
        AuthService(baseUrl: 'http://10.0.2.2:8000/api/v1');
    _controllers = List.generate(_otpLength, (_) => TextEditingController());
    _previousValues = List.filled(_otpLength, '');
    _focusNodes = List.generate(_otpLength, (index) {
      final node = FocusNode(
        onKeyEvent: (node, event) => _handleKeyEvent(index, event),
      );
      node.addListener(_handleFocusChange);
      return node;
    });

    _startExpiryTimer();
    if (widget.skipInitialResendCooldown) {
      _resendRemainingSeconds = 0;
    } else {
      _startResendTimer();
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focusNodes[0].requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _expiryTimer?.cancel();
    _resendTimer?.cancel();
    for (final controller in _controllers) {
      controller.dispose();
    }
    for (final node in _focusNodes) {
      node.removeListener(_handleFocusChange);
      node.dispose();
    }
    super.dispose();
  }

  void _handleFocusChange() {
    if (mounted) {
      setState(() {});
    }
  }

  void _startExpiryTimer() {
    _expiryTimer?.cancel();
    _expiryRemainingSeconds = widget.codeExpirationDuration.inSeconds.clamp(
      0,
      36000,
    );
    if (_expiryRemainingSeconds == 0) return;

    _expiryTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_expiryRemainingSeconds <= 1) {
        timer.cancel();
        setState(() => _expiryRemainingSeconds = 0);
      } else {
        setState(() => _expiryRemainingSeconds--);
      }
    });
  }

  void _startResendTimer() {
    _resendTimer?.cancel();
    _resendRemainingSeconds = widget.resendCooldownDuration.inSeconds.clamp(
      0,
      3600,
    );
    if (_resendRemainingSeconds == 0) return;

    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendRemainingSeconds <= 1) {
        timer.cancel();
        setState(() => _resendRemainingSeconds = 0);
      } else {
        setState(() => _resendRemainingSeconds--);
      }
    });
  }

  String get _currentCode =>
      _controllers.map((controller) => controller.text).join();

  bool get _isCodeComplete =>
      _controllers.every((controller) => controller.text.length == 1);

  KeyEventResult _handleKeyEvent(int index, KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.backspace) {
      return KeyEventResult.ignored;
    }

    if (_controllers[index].text.isEmpty && index > 0) {
      _controllers[index - 1].clear();
      _previousValues[index - 1] = '';
      _focusNodes[index - 1].requestFocus();
      setState(() => _errorMessage = null);
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  void _handleDigitChanged(int index, String rawValue) {
    final digitsOnly = rawValue.replaceAll(RegExp(r'\D'), '');
    final previous = _previousValues[index];

    if (_errorMessage != null) {
      _errorMessage = null;
    }

    // Handle clearing the current box.
    if (digitsOnly.isEmpty) {
      _setBoxText(index, '');
      setState(() {});
      return;
    }

    // Handle typing a single digit into an already-filled box by replacing it.
    if (digitsOnly.length == 2 && previous.length == 1) {
      final String replacement;
      if (digitsOnly.startsWith(previous)) {
        replacement = digitsOnly[1];
      } else if (digitsOnly.endsWith(previous)) {
        replacement = digitsOnly[0];
      } else {
        _applyPastedDigits(index, digitsOnly);
        return;
      }
      _setBoxText(index, replacement);
      _advanceFocusFrom(index);
      setState(() {});
      return;
    }

    // Handle pasted or autofilled multi-digit strings.
    if (digitsOnly.length > 1) {
      _applyPastedDigits(index, digitsOnly);
      return;
    }

    // Standard single-digit input.
    _setBoxText(index, digitsOnly);
    _advanceFocusFrom(index);
    setState(() {});
  }

  void _applyPastedDigits(int startIndex, String digits) {
    final start = digits.length >= _otpLength ? 0 : startIndex;
    var cursor = start;

    for (var i = 0; i < digits.length && cursor < _otpLength; i++, cursor++) {
      _setBoxText(cursor, digits[i]);
    }

    final nextEmpty = _controllers.indexWhere((c) => c.text.isEmpty);
    if (nextEmpty == -1) {
      FocusScope.of(context).unfocus();
    } else {
      final target = cursor < _otpLength ? cursor : nextEmpty;
      _focusNodes[target].requestFocus();
    }
    setState(() {});
  }

  void _setBoxText(int index, String value) {
    _previousValues[index] = value;
    final controller = _controllers[index];
    if (controller.text != value) {
      controller.value = TextEditingValue(
        text: value,
        selection: TextSelection.collapsed(offset: value.length),
      );
    } else {
      controller.selection = TextSelection.collapsed(offset: value.length);
    }
  }

  void _advanceFocusFrom(int index) {
    if (index < _otpLength - 1) {
      _focusNodes[index + 1].requestFocus();
    } else if (_isCodeComplete) {
      FocusScope.of(context).unfocus();
    }
  }

  Future<void> _handleVerify() async {
    if (_isVerifying || _isResending) return;

    FocusScope.of(context).unfocus();

    if (_expiryRemainingSeconds == 0) {
      setState(() {
        _errorMessage = 'This code has expired. Please request a new one.';
      });
      return;
    }

    if (!_isCodeComplete) {
      setState(() {
        _errorMessage = 'Please enter all 6 digits of your verification code.';
      });
      final firstEmpty = _controllers.indexWhere((c) => c.text.isEmpty);
      if (firstEmpty != -1) {
        _focusNodes[firstEmpty].requestFocus();
      }
      return;
    }

    setState(() {
      _isVerifying = true;
      _errorMessage = null;
    });

    try {
      final ({bool success, String message}) result;
      AuthResult? authResult;
      if (widget.onVerify != null) {
        result = await widget.onVerify!(_currentCode);
      } else {
        authResult = await _authService.verifySignupOtp(
          email: widget.email,
          token: _currentCode,
        );
        result = (success: authResult.success, message: authResult.message);
      }
      if (!mounted) return;

      setState(() => _isVerifying = false);

      if (result.success) {
        final confirmationMessage = result.message.isNotEmpty
            ? result.message
            : 'Email verified successfully. Please sign in.';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(confirmationMessage)),
        );
        if (authResult?.hasSession == true && widget.onAuthenticated != null) {
          widget.onAuthenticated!(authResult!);
        } else if (widget.onVerified != null) {
          widget.onVerified!();
        } else {
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => LoginScreen(
              authService: _authService,
              onAuthenticated: widget.onAuthenticated,
            )),
            (route) => false,
          );
        }
      } else {
        setState(() {
          _errorMessage = result.message.isNotEmpty
              ? result.message
              : 'Invalid verification code. Please try again.';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isVerifying = false;
        _errorMessage = 'Something went wrong. Please try again.';
      });
    }
  }

  Future<void> _handleResend() async {
    if (_resendRemainingSeconds > 0 || _isResending || _isVerifying) return;

    FocusScope.of(context).unfocus();
    setState(() {
      _isResending = true;
      _errorMessage = null;
    });

    try {
      final ({bool success, String message}) result;
      if (widget.onResend != null) {
        result = await widget.onResend!();
      } else {
        final authResult = await _authService.resendSignupOtp(
          email: widget.email,
        );
        result = (success: authResult.success, message: authResult.message);
      }
      if (!mounted) return;

      setState(() => _isResending = false);

      if (result.success) {
        _resetAfterResend();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result.message.isNotEmpty
                  ? result.message
                  : 'A new code was sent to ${widget.email}',
            ),
          ),
        );
      } else {
        setState(() {
          _errorMessage = result.message.isNotEmpty
              ? result.message
              : 'Unable to resend code right now. Please try again.';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isResending = false;
        _errorMessage = 'Unable to resend code right now. Please try again.';
      });
    }
  }

  void _resetAfterResend() {
    for (var i = 0; i < _otpLength; i++) {
      _setBoxText(i, '');
    }
    _isResending = false;
    _startExpiryTimer();
    _startResendTimer();
    setState(() {});
    _focusNodes[0].requestFocus();
  }

  void _handleBack() {
    if (widget.onBack != null) {
      widget.onBack!();
      return;
    }
    Navigator.of(context).maybePop();
  }

  void _handleChangeEmail() {
    if (widget.onChangeEmail != null) {
      widget.onChangeEmail!();
      return;
    }
    Navigator.of(context).maybePop();
  }

  String _formatMinutesSeconds(int totalSeconds) {
    final minutes = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  String _formatResendTime(int totalSeconds) {
    final minutes = totalSeconds ~/ 60;
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _OtpColors.softBackground,
      resizeToAvoidBottomInset: true,
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(context),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: _buildBody(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return ClipRRect(
      borderRadius: const BorderRadius.only(
        bottomLeft: Radius.circular(26),
        bottomRight: Radius.circular(26),
      ),
      child: Container(
        color: _OtpColors.deepNavy,
        child: Stack(
          children: [
            const Positioned.fill(
              child: CustomPaint(
                painter: _HeaderRingsPainter(),
              ),
            ),
            SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 14, 22, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Top bar: Back button + DAYLA brand mark
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _BackCircleButton(onTap: _handleBack),
                        const _DaylaBrandMark(),
                      ],
                    ),
                    const SizedBox(height: 24),
                    // Teal mail icon badge
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: _OtpColors.teal,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.mail_outline_rounded,
                          color: _OtpColors.white,
                          size: 26,
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    // Headline
                    Text(
                      'Verify your email',
                      style: GoogleFonts.sora(
                        fontSize: 27,
                        fontWeight: FontWeight.w700,
                        color: _OtpColors.white,
                        letterSpacing: -0.4,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    // Subtitle + email
                    Text(
                      'We sent a 6-digit code to',
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                        color: _OtpColors.textOnNavy,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.email,
                      style: GoogleFonts.inter(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: _OtpColors.white,
                        height: 1.4,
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

  Widget _buildBody(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 34, 24, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildOtpBoxes(),
          const SizedBox(height: 20),
          _buildExpirationRow(),
          if (_errorMessage != null) ...[
            const SizedBox(height: 14),
            _buildErrorBanner(_errorMessage!),
          ],
          const SizedBox(height: 22),
          _buildVerifyButton(),
          const SizedBox(height: 20),
          _buildResendRow(),
          const SizedBox(height: 12),
          _buildChangeEmailAction(),
          const SizedBox(height: 28),
          _buildHelpInfoCard(),
        ],
      ),
    );
  }

  Widget _buildOtpBoxes() {
    return AutofillGroup(
      child: LayoutBuilder(
        builder: (context, constraints) {
          const spacing = 8.0;
          final available = constraints.maxWidth - (spacing * (_otpLength - 1));
          final boxWidth = (available / _otpLength).clamp(40.0, 56.0);
          final boxHeight = (boxWidth * 1.12).clamp(50.0, 62.0);

          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(_otpLength, (index) {
              final controller = _controllers[index];
              final focusNode = _focusNodes[index];
              final isFilled = controller.text.isNotEmpty;
              final isFocused = focusNode.hasFocus;

              final Color fillColor = isFilled
                  ? _OtpColors.lightMint
                  : _OtpColors.white;

              final Color borderColor = _errorMessage != null && !isFocused
                  ? _OtpColors.softCoral
                  : (isFocused || isFilled)
                      ? _OtpColors.teal
                      : _OtpColors.boxBorder;

              final double borderWidth = isFocused ? 2.0 : 1.3;

              return GestureDetector(
                onTap: _isVerifying ? null : () => focusNode.requestFocus(),
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  curve: Curves.easeOut,
                  width: boxWidth,
                  height: boxHeight,
                  decoration: BoxDecoration(
                    color: fillColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: borderColor, width: borderWidth),
                    boxShadow: isFocused
                        ? [
                            BoxShadow(
                              color: _OtpColors.teal.withValues(alpha: 0.22),
                              spreadRadius: 2.5,
                              blurRadius: 0,
                            ),
                          ]
                        : null,
                  ),
                  alignment: Alignment.center,
                  child: TextField(
                    controller: controller,
                    focusNode: focusNode,
                    enabled: !_isVerifying,
                    keyboardType: TextInputType.number,
                    textInputAction: index == _otpLength - 1
                        ? TextInputAction.done
                        : TextInputAction.next,
                    textAlign: TextAlign.center,
                    textAlignVertical: TextAlignVertical.center,
                    cursorColor: _OtpColors.teal,
                    autofillHints: const [AutofillHints.oneTimeCode],
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                    ],
                    style: GoogleFonts.inter(
                      fontSize: 21,
                      fontWeight: FontWeight.w700,
                      color: _OtpColors.deepNavy,
                      height: 1.1,
                    ),
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      filled: false,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.zero,
                      counterText: '',
                    ),
                    onTap: () {
                      controller.selection = TextSelection.collapsed(
                        offset: controller.text.length,
                      );
                    },
                    onChanged: (value) => _handleDigitChanged(index, value),
                    onSubmitted: (_) {
                      if (index == _otpLength - 1) {
                        _handleVerify();
                      }
                    },
                  ),
                ),
              );
            }),
          );
        },
      ),
    );
  }

  Widget _buildExpirationRow() {
    final isExpired = _expiryRemainingSeconds == 0;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          Icons.access_time_rounded,
          size: 16,
          color: isExpired ? _OtpColors.softCoral : _OtpColors.mutedText,
        ),
        const SizedBox(width: 6),
        if (isExpired)
          Text(
            'Code expired',
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: _OtpColors.softCoral,
            ),
          )
        else
          Text.rich(
            TextSpan(
              text: 'Code expires in  ',
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w400,
                color: _OtpColors.mutedText,
              ),
              children: [
                TextSpan(
                  text: _formatMinutesSeconds(_expiryRemainingSeconds),
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _OtpColors.deepNavy,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildErrorBanner(String message) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: _OtpColors.coralTint,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: _OtpColors.softCoral.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 18,
            color: _OtpColors.coralDark,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: GoogleFonts.inter(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: _OtpColors.coralDark,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVerifyButton() {
    return SizedBox(
      height: 52,
      child: ElevatedButton(
        onPressed: _isVerifying ? null : _handleVerify,
        style: ElevatedButton.styleFrom(
          backgroundColor: _OtpColors.teal,
          disabledBackgroundColor: _OtpColors.teal.withValues(alpha: 0.72),
          foregroundColor: _OtpColors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: _isVerifying
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.3,
                  valueColor: AlwaysStoppedAnimation<Color>(_OtpColors.white),
                ),
              )
            : Text(
                'Verify',
                style: GoogleFonts.inter(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: _OtpColors.white,
                ),
              ),
      ),
    );
  }

  Widget _buildResendRow() {
    final canResend = _resendRemainingSeconds == 0 && !_isResending;

    return Center(
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            "Didn't receive it? ",
            style: GoogleFonts.inter(
              fontSize: 13.5,
              fontWeight: FontWeight.w400,
              color: _OtpColors.mutedText,
            ),
          ),
          if (_isResending)
            Text(
              'Sending...',
              style: GoogleFonts.inter(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: _OtpColors.teal,
              ),
            )
          else if (canResend)
            GestureDetector(
              onTap: _handleResend,
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  'Resend code',
                  style: GoogleFonts.inter(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: _OtpColors.teal,
                  ),
                ),
              ),
            )
          else
            Text(
              'Resend in ${_formatResendTime(_resendRemainingSeconds)}',
              style: GoogleFonts.inter(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: _OtpColors.mutedText,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildChangeEmailAction() {
    return Center(
      child: GestureDetector(
        onTap: _isVerifying ? null : _handleChangeEmail,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Text(
            'Change email address',
            style: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: _OtpColors.darkTeal,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHelpInfoCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: _OtpColors.lightMint,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(
              Icons.info_outline_rounded,
              size: 19,
              color: _OtpColors.darkTeal,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              "Can't find it? Check your spam folder, or make sure your email address is correct.",
              style: GoogleFonts.inter(
                fontSize: 12.5,
                fontWeight: FontWeight.w400,
                color: _OtpColors.deepNavy.withValues(alpha: 0.78),
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────
//  Header Subcomponents
// ─────────────────────────────────────────────
class _BackCircleButton extends StatelessWidget {
  const _BackCircleButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: _OtpColors.white.withValues(alpha: 0.14),
      shape: const CircleBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: const SizedBox(
          width: 40,
          height: 40,
          child: Center(
            child: Icon(
              Icons.chevron_left_rounded,
              color: _OtpColors.white,
              size: 24,
            ),
          ),
        ),
      ),
    );
  }
}

class _DaylaBrandMark extends StatelessWidget {
  const _DaylaBrandMark();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: _OtpColors.teal,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Center(
            child: CustomPaint(
              size: const Size(20, 20),
              painter: _TrendBadgePainter(),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          'DAYLA',
          style: GoogleFonts.sora(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: _OtpColors.white,
            letterSpacing: 1.2,
          ),
        ),
      ],
    );
  }
}

class _TrendBadgePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final curvePaint = Paint()
      ..color = _OtpColors.white
      ..strokeWidth = 2.3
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
      ..color = _OtpColors.warmAmber
      ..style = PaintingStyle.fill;
    canvas.drawCircle(
      Offset(size.width * 0.82, size.height * 0.22),
      2.6,
      dotPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _HeaderRingsPainter extends CustomPainter {
  const _HeaderRingsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.89, size.height * 0.58);
    final ringPaint = Paint()
      ..color = _OtpColors.white.withValues(alpha: 0.08)
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;

    canvas.drawCircle(center, 62, ringPaint);
    canvas.drawCircle(center, 102, ringPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
