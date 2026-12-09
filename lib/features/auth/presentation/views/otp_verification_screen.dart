import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/features/auth/presentation/auth_form.dart';
import 'package:wayhunter_mobile/features/auth/presentation/auth_visuals.dart';

// =====================================================
// OTP API RESULT CONTRACT
// =====================================================

enum OtpVerificationResult {
  verified,
  wrongCode,
  invalidOrExpired,
  expired,
  networkError,
}

enum _OtpVisualState { idle, verifying, rejected, verified }

// =====================================================
// OTP VERIFICATION SCREEN
// =====================================================

class OtpVerificationScreen extends StatefulWidget {
  const OtpVerificationScreen({
    super.key,
    required this.email,
    this.onVerify,
    this.onResend,
    this.onVerified,
    this.initialCooldownSeconds = 0,
    this.resendCooldownSeconds = 60,
  });

  final String email;

  final VoidCallback? onVerified;

  final Future<OtpVerificationResult> Function(String code)? onVerify;

  final Future<bool> Function()? onResend;

  final int initialCooldownSeconds;
  final int resendCooldownSeconds;

  @override
  State<OtpVerificationScreen> createState() => _OtpVerificationScreenState();
}

class _OtpVerificationScreenState extends State<OtpVerificationScreen>
    with TickerProviderStateMixin {
  final _otpController = TextEditingController();

  final _otpFocus = FocusNode();

  late final AnimationController _morphController;

  late final AnimationController _pulseController;

  Timer? _countdownTimer;

  int _secondsRemaining = 0;

  bool _isVerifying = false;
  bool _isResending = false;
  bool _completed = false;

  bool _isError = false;

  String? _message;

  _OtpVisualState _visualState = _OtpVisualState.idle;

  static const _successColor = Color(0xFF159B69);

  static const _errorColor = Color(0xFFDC4057);

  bool get _busy => _isVerifying || _isResending || _completed;

  bool get _reduceMotion =>
      const bool.fromEnvironment('WAYHUNTER_STATIC_DECORATIONS') ||
      MediaQuery.of(context).disableAnimations;

  // ===================================================
  // ANIMATION CONTROLLERS
  // ===================================================

  @override
  void initState() {
    super.initState();

    assert(widget.initialCooldownSeconds >= 0);
    assert(widget.resendCooldownSeconds > 0);

    _morphController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
      reverseDuration: const Duration(milliseconds: 650),
    );

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );

    _otpController.addListener(_onOtpChanged);

    _otpFocus.addListener(_onFocusChanged);

    _beginCountdown(widget.initialCooldownSeconds);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (const bool.fromEnvironment('WAYHUNTER_STATIC_DECORATIONS') ||
        _reduceMotion) {
      _pulseController.stop();
    } else if (!_pulseController.isAnimating) {
      _pulseController.repeat(reverse: true);
    }
  }

  void _onOtpChanged() {
    if (!mounted) return;

    setState(() {
      if (!_busy && _isError) {
        _message = null;
        _isError = false;
        _visualState = _OtpVisualState.idle;
      }
    });
  }

  void _onFocusChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  // ===================================================
  // EXISTING RESEND COUNTDOWN
  // ===================================================

  void _beginCountdown(int seconds) {
    _countdownTimer?.cancel();

    _secondsRemaining = math.max(0, seconds);

    if (_secondsRemaining <= 0) return;

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }

      setState(() {
        if (_secondsRemaining > 0) {
          _secondsRemaining--;
        }

        if (_secondsRemaining == 0) {
          timer.cancel();
        }
      });
    });
  }

  // ===================================================
  // PLAY CIRCULAR TRANSFORMATION
  // ===================================================

  Future<void> _playMorphForward() async {
    if (const bool.fromEnvironment('WAYHUNTER_STATIC_DECORATIONS') ||
        _reduceMotion) {
      _morphController.value = 1;
      return;
    }

    await _morphController.forward(from: 0).orCancel;
  }

  Future<void> _playMorphReverse() async {
    if (const bool.fromEnvironment('WAYHUNTER_STATIC_DECORATIONS') ||
        _reduceMotion) {
      _morphController.value = 0;
      return;
    }

    await _morphController.reverse().orCancel;
  }

  // ===================================================
  // VERIFY OTP USING REAL API RESPONSE
  // ===================================================

  Future<void> _verifyOtp() async {
    if (_busy) return;

    final code = _otpController.text.trim();

    if (!RegExp(r'^[0-9]{6}$').hasMatch(code)) {
      setState(() {
        _message = 'Enter a valid 6-digit OTP';
        _isError = true;
      });

      _otpFocus.requestFocus();
      return;
    }

    final verify = widget.onVerify;

    if (verify == null) {
      setState(() {
        _message = 'Verification API not connected yet';
        _isError = true;
      });

      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _isVerifying = true;
      _message = null;
      _isError = false;
      _visualState = _OtpVisualState.verifying;
    });

    try {
      // Do not assume success.
      // Wait for the actual backend verification result.

      final result = await verify(code);

      if (!mounted) return;

      if (result == OtpVerificationResult.verified) {
        await _showSuccessAnimation();

        if (!mounted) return;

        widget.onVerified?.call();
      } else {
        final message = switch (result) {
          OtpVerificationResult.wrongCode => 'Incorrect OTP. Please try again.',

          OtpVerificationResult.invalidOrExpired =>
            'Incorrect or expired OTP. Try again or request a new code.',

          OtpVerificationResult.expired => 'OTP expired. Request a new code.',

          OtpVerificationResult.networkError => 'Network error. Please retry.',

          OtpVerificationResult.verified => 'Email verified successfully',
        };

        if (result == OtpVerificationResult.networkError) {
          setState(() {
            _visualState = _OtpVisualState.idle;
            _message = message;
            _isError = true;
          });
        } else {
          await _showRejectedAnimation(message);
        }
      }
    } on TickerCanceled {
      // The screen was disposed during an animation.
    } catch (error) {
      if (!mounted) return;

      _morphController.value = 0;

      setState(() {
        _visualState = _OtpVisualState.idle;
        _message = authErrorMessage(error);
        _isError = true;
      });
    } finally {
      if (mounted) {
        setState(() {
          _isVerifying = false;
        });
      }
    }
  }

  // ===================================================
  // CORRECT OTP ANIMATION
  // ===================================================

  Future<void> _showSuccessAnimation() async {
    setState(() {
      _completed = true;

      _visualState = _OtpVisualState.verified;

      _message = 'Email verified successfully';

      _isError = false;
    });

    _countdownTimer?.cancel();

    await _playMorphForward();

    if (!mounted) return;

    if (!_reduceMotion) {
      await Future<void>.delayed(const Duration(milliseconds: 850));
    }
  }

  // ===================================================
  // INCORRECT OTP ANIMATION
  // ===================================================

  Future<void> _showRejectedAnimation(String message) async {
    setState(() {
      _visualState = _OtpVisualState.rejected;
      _message = message;
      _isError = true;
    });

    await _playMorphForward();

    if (!mounted) return;

    if (!_reduceMotion) {
      await Future<void>.delayed(const Duration(milliseconds: 550));
    }

    if (!mounted) return;

    await _playMorphReverse();

    if (!mounted) return;

    setState(() {
      _visualState = _OtpVisualState.idle;
    });

    // Keep the entered code so the user can correct it.
    // The existing retry functionality is preserved.
  }

  // ===================================================
  // EXISTING RESEND OTP API
  // ===================================================

  Future<void> _resendOtp() async {
    if (_busy || _secondsRemaining > 0) return;

    final resend = widget.onResend;

    if (resend == null) {
      setState(() {
        _message = 'Resend API not connected yet';
        _isError = true;
      });

      return;
    }

    setState(() {
      _isResending = true;
      _message = null;
      _isError = false;
    });

    try {
      final success = await resend();

      if (!mounted) return;

      if (success) {
        _otpController.clear();

        _morphController.value = 0;

        _beginCountdown(widget.resendCooldownSeconds);
      }

      setState(() {
        _visualState = _OtpVisualState.idle;

        _isError = !success;

        _message = success
            ? 'A new OTP has been requested'
            : 'Could not resend OTP. Please retry.';
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        if (error is ApiException && error.statusCode == 429) {
          _beginCountdown(
            error.retryAfterSeconds ?? widget.resendCooldownSeconds,
          );
        }

        _message = authErrorMessage(error);

        _isError = true;
      });
    } finally {
      if (mounted) {
        setState(() {
          _isResending = false;
        });
      }
    }
  }

  // ===================================================
  // ANIMATION STATE COLORS
  // ===================================================

  Color get _stateColor {
    return switch (_visualState) {
      _OtpVisualState.verified => _successColor,
      _OtpVisualState.rejected => _errorColor,
      _OtpVisualState.verifying => AuthBlue.blue,
      _OtpVisualState.idle => _isError ? _errorColor : AuthBlue.gold,
    };
  }

  // ===================================================
  // INDIVIDUAL OTP DIGIT BOX
  // ===================================================

  Widget _digitBox({
    required int index,
    required double width,
    required double height,
    required double progress,
    required double pulse,
  }) {
    final code = _otpController.text;

    final hasDigit = index < code.length;

    final active =
        !_busy && _otpFocus.hasFocus && index == math.min(code.length, 5);

    final highlighted =
        active ||
        _visualState == _OtpVisualState.verified ||
        _visualState == _OtpVisualState.rejected;

    final borderColor = highlighted
        ? _stateColor
        : hasDigit
        ? AuthBlue.blue
        : const Color(0xFFB9D6E6);

    final opacity = _visualState == _OtpVisualState.verified
        ? (1 - (progress - 0.65) / 0.35).clamp(0.0, 1.0).toDouble()
        : 1.0;

    return Opacity(
      opacity: opacity,

      child: Container(
        width: width,
        height: height,

        alignment: Alignment.center,

        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12 + progress * 5),

          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,

            colors: [
              Colors.white.withValues(alpha: 0.96),

              borderColor.withValues(alpha: highlighted ? 0.17 : 0.06),
            ],
          ),

          border: Border.all(color: borderColor, width: highlighted ? 2 : 1.2),

          boxShadow: [
            if (highlighted)
              BoxShadow(
                color: borderColor.withValues(alpha: 0.18 + pulse * 0.18),

                blurRadius: 10 + pulse * 10,

                spreadRadius: 1,
              ),
          ],
        ),

        child: hasDigit
            ? Text(
                code[index],

                style: TextStyle(
                  color: _visualState == _OtpVisualState.rejected
                      ? _errorColor
                      : AuthBlue.navy,

                  fontSize: width * 0.52,

                  fontWeight: FontWeight.w900,
                ),
              )
            : active
            ? Opacity(
                opacity: 0.3 + pulse * 0.7,

                child: Container(width: 2, height: 22, color: AuthBlue.gold),
              )
            : Container(
                width: 7,
                height: 7,

                decoration: const BoxDecoration(
                  color: Color(0xFFC4D8E5),
                  shape: BoxShape.circle,
                ),
              ),
      ),
    );
  }

  // ===================================================
  // CIRCULAR SUCCESS / ERROR SYMBOL
  // ===================================================

  Widget _resultSymbol(double progress) {
    final verified = _visualState == _OtpVisualState.verified;

    final rejected = _visualState == _OtpVisualState.rejected;

    if (!verified && !rejected) {
      return const SizedBox.shrink();
    }

    final reveal = ((progress - 0.45) / 0.55).clamp(0.0, 1.0).toDouble();

    if (reveal == 0) {
      return const SizedBox.shrink();
    }

    final color = verified ? _successColor : _errorColor;

    return Opacity(
      opacity: reveal,

      child: Transform.scale(
        scale: 0.65 + reveal * 0.35,

        child: Container(
          width: verified ? 82 : 64,
          height: verified ? 82 : 64,

          decoration: BoxDecoration(
            shape: BoxShape.circle,

            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,

              colors: [Colors.white, color.withValues(alpha: 0.14)],
            ),

            border: Border.all(color: color, width: 2.4),

            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.34),
                blurRadius: 28,
                spreadRadius: 4,
              ),
            ],
          ),

          child: Icon(
            verified ? Icons.check_rounded : Icons.close_rounded,

            size: verified ? 49 : 38,

            color: color,
          ),
        ),
      ),
    );
  }

  // ===================================================
  // VIDEO-STYLE SIX BOX TRANSFORMATION
  // ===================================================

  Widget _animatedOtpBoxes() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = math.min(constraints.maxWidth, 350.0);

        const gap = 6.0;

        final boxWidth = math.min(48.0, (availableWidth - gap * 5) / 6);

        final boxHeight = math.min(60.0, boxWidth * 1.30);

        final rowWidth = boxWidth * 6 + gap * 5;

        final circleRadius = math.min(75.0, availableWidth * 0.28);

        const canvasHeight = 216.0;

        final center = Offset(availableWidth / 2, canvasHeight / 2);

        return Center(
          child: SizedBox(
            width: availableWidth,

            child: AnimatedBuilder(
              animation: Listenable.merge([
                _morphController,
                _pulseController,
                _otpController,
                _otpFocus,
              ]),

              builder: (context, child) {
                final progress = Curves.easeInOutCubic.transform(
                  _morphController.value,
                );

                final pulse = _pulseController.value;

                final height =
                    boxHeight + (canvasHeight - boxHeight) * progress;

                final shiftY = (canvasHeight - height) / 2;

                return SizedBox(
                  height: height,

                  child: Stack(
                    clipBehavior: Clip.none,

                    children: [
                      // Moving glow and circular outline.

                      if (progress > 0)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: CustomPaint(
                              painter: _OtpRingPainter(
                                progress: progress,

                                pulse: pulse,

                                color: _stateColor,

                                radius: circleRadius,
                              ),
                            ),
                          ),
                        ),

                      // Six boxes move from a row
                      // into a circular arrangement.
                      for (int i = 0; i < 6; i++)
                        Builder(
                          builder: (context) {
                            final start = Offset(
                              (availableWidth - rowWidth) / 2 +
                                  i * (boxWidth + gap) +
                                  boxWidth / 2,

                              canvasHeight / 2,
                            );

                            final angle = -math.pi / 2 + i * math.pi / 3;

                            final end = Offset(
                              center.dx + math.cos(angle) * circleRadius,

                              center.dy + math.sin(angle) * circleRadius,
                            );

                            final position = Offset.lerp(start, end, progress)!;

                            final scale = 1 - progress * 0.18;

                            final currentWidth = boxWidth * scale;

                            final currentHeight = boxHeight * scale;

                            return Positioned(
                              left: position.dx - currentWidth / 2,

                              top: position.dy - currentHeight / 2 - shiftY,

                              child: _digitBox(
                                index: i,
                                width: currentWidth,
                                height: currentHeight,
                                progress: progress,
                                pulse: pulse,
                              ),
                            );
                          },
                        ),

                      // Green tick or red cross.
                      if (progress > 0)
                        Positioned.fill(
                          child: Center(child: _resultSymbol(progress)),
                        ),

                      // A real editable input receives
                      // all six OTP digits.
                      //
                      // This supports paste, selection,
                      // keyboard entry and OTP autofill.
                      if (progress == 0)
                        Positioned.fill(
                          child: AbsorbPointer(
                            absorbing: _busy,

                            child: Opacity(
                              opacity: 0.01,

                              child: TextField(
                                controller: _otpController,

                                focusNode: _otpFocus,

                                enabled: !_busy,

                                keyboardType: TextInputType.number,

                                textInputAction: TextInputAction.done,

                                autofillHints: const [
                                  AutofillHints.oneTimeCode,
                                ],

                                maxLength: 6,

                                autocorrect: false,

                                enableSuggestions: false,

                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,

                                  LengthLimitingTextInputFormatter(6),
                                ],

                                textAlign: TextAlign.center,

                                style: const TextStyle(fontSize: 20),

                                decoration: const InputDecoration(
                                  labelText: '6-digit OTP',
                                  counterText: '',
                                  border: InputBorder.none,
                                ),

                                onSubmitted: (_) {
                                  if (!_busy) {
                                    _verifyOtp();
                                  }
                                },
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  // ===================================================
  // ANIMATED EMAIL ICON
  // ===================================================

  Widget _emailIcon() {
    return Center(
      child: AnimatedBuilder(
        animation: _pulseController,

        builder: (context, child) {
          return Container(
            width: 90,
            height: 90,

            decoration: BoxDecoration(
              shape: BoxShape.circle,

              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,

                colors: [Colors.white, Color(0xFFE0F2FF)],
              ),

              border: Border.all(color: AuthBlue.gold, width: 1.6),

              boxShadow: [
                BoxShadow(
                  color: AuthBlue.gold.withValues(
                    alpha: 0.14 + _pulseController.value * 0.16,
                  ),

                  blurRadius: 20,

                  spreadRadius: 1 + _pulseController.value * 3,
                ),
              ],
            ),

            child: const Icon(
              Icons.mark_email_read_outlined,
              color: AuthBlue.blue,
              size: 43,
            ),
          );
        },
      ),
    );
  }

  // ===================================================
  // RESEND SECTION
  // ===================================================

  Widget _resendSection() {
    if (_secondsRemaining > 0) {
      return Column(
        children: [
          const Text(
            'Resend code in',

            style: TextStyle(color: AuthBlue.navy, fontSize: 13),
          ),

          const SizedBox(height: 9),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),

            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.7),

              borderRadius: BorderRadius.circular(30),

              border: Border.all(color: AuthBlue.gold),
            ),

            child: Row(
              mainAxisSize: MainAxisSize.min,

              children: [
                const Icon(
                  Icons.timer_outlined,
                  color: AuthBlue.darkGold,
                  size: 19,
                ),

                const SizedBox(width: 8),

                Text(
                  '$_secondsRemaining '
                  '${_secondsRemaining == 1 ? 'second' : 'seconds'}',

                  style: const TextStyle(
                    color: AuthBlue.navy,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return Column(
      children: [
        const Text(
          "Didn't receive the code?",

          style: TextStyle(color: AuthBlue.navy, fontSize: 13),
        ),

        TextButton(
          onPressed: _busy ? null : _resendOtp,

          child: Text(
            _isResending ? 'Resending...' : 'Resend OTP',

            style: const TextStyle(
              color: AuthBlue.blue,
              fontWeight: FontWeight.w800,
              fontSize: 15,
            ),
          ),
        ),
      ],
    );
  }

  // ===================================================
  // MAIN GLASS OTP CARD
  // ===================================================

  Widget _verificationCard() {
    return AuthGlassCard(
      padding: const EdgeInsets.fromLTRB(18, 24, 18, 20),

      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,

        children: [
          _emailIcon(),

          const SizedBox(height: 20),

          const Text(
            'OTP Verification',
            textAlign: TextAlign.center,

            style: TextStyle(
              color: AuthBlue.navy,
              fontSize: 28,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.5,
            ),
          ),

          const SizedBox(height: 12),

          const Text(
            'Enter the verification code sent to',
            textAlign: TextAlign.center,

            style: TextStyle(color: AuthBlue.navy, fontSize: 14),
          ),

          const SizedBox(height: 7),

          Text(
            widget.email,
            textAlign: TextAlign.center,

            style: const TextStyle(
              color: AuthBlue.blue,
              fontWeight: FontWeight.w800,
              fontSize: 14,
            ),
          ),

          const SizedBox(height: 28),

          if (!_completed)
            const Text(
              'Enter 6-digit OTP',
              textAlign: TextAlign.center,

              style: TextStyle(
                color: AuthBlue.navy,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),

          const SizedBox(height: 12),

          _animatedOtpBoxes(),

          const SizedBox(height: 20),

          if (_message case final message?)
            Padding(
              padding: const EdgeInsets.only(bottom: 18),

              child: _completed
                  ? Text(
                      message,
                      textAlign: TextAlign.center,

                      style: const TextStyle(
                        color: _successColor,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    )
                  : AuthFeedback(message, isError: _isError),
            ),

          if (!_completed) ...[
            AuthAnimatedPrimaryButton(
              label: 'Verify OTP',

              loading: _isVerifying,

              onPressed: _busy ? null : _verifyOtp,
            ),

            const SizedBox(height: 20),

            Container(
              height: 1,

              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.transparent,
                    AuthBlue.gold,
                    AuthBlue.lightGold,
                    AuthBlue.gold,
                    Colors.transparent,
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            _resendSection(),
          ] else ...[
            const Text(
              "You're all set!",
              textAlign: TextAlign.center,

              style: TextStyle(
                color: _successColor,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),

            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }

  // ===================================================
  // HEADER
  // ===================================================

  Widget _header() {
    return Row(
      children: [
        IconButton.outlined(
          tooltip: 'Back',

          onPressed: _completed ? null : () => Navigator.maybePop(context),

          style: IconButton.styleFrom(
            backgroundColor: Colors.white.withValues(alpha: 0.7),

            side: const BorderSide(color: AuthBlue.gold),
          ),

          icon: const Icon(Icons.arrow_back_rounded, color: AuthBlue.navy),
        ),

        const Expanded(child: AuthBrand(compact: true)),

        const SizedBox(width: 48),
      ],
    );
  }

  // ===================================================
  // RESPONSIVE SCREEN
  // ===================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AuthBlue.pale,

      body: AuthBlueBackground(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,

                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 20,
                ),

                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: constraints.maxHeight > 40
                        ? constraints.maxHeight - 40
                        : 0,
                  ),

                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),

                      child: Column(
                        mainAxisSize: MainAxisSize.min,

                        crossAxisAlignment: CrossAxisAlignment.stretch,

                        children: [
                          _header(),

                          const SizedBox(height: 24),

                          TweenAnimationBuilder<double>(
                            tween: Tween<double>(begin: 0, end: 1),

                            duration: _reduceMotion
                                ? Duration.zero
                                : const Duration(milliseconds: 700),

                            curve: Curves.easeOutCubic,

                            builder: (context, value, child) {
                              return Opacity(
                                opacity: value,

                                child: Transform.translate(
                                  offset: Offset(0, 18 * (1 - value)),

                                  child: child,
                                ),
                              );
                            },

                            child: _verificationCard(),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  // ===================================================
  // CLEAN UP CONTROLLERS
  // ===================================================

  @override
  void dispose() {
    _countdownTimer?.cancel();

    _otpController.removeListener(_onOtpChanged);

    _otpFocus.removeListener(_onFocusChanged);

    _otpController.dispose();

    _otpFocus.dispose();

    _morphController.dispose();

    _pulseController.dispose();

    super.dispose();
  }
}

// =====================================================
// GLOWING CIRCULAR OTP ANIMATION PAINTER
// =====================================================

class _OtpRingPainter extends CustomPainter {
  const _OtpRingPainter({
    required this.progress,
    required this.pulse,
    required this.color,
    required this.radius,
  });

  final double progress;
  final double pulse;
  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);

    final currentRadius = radius * progress;

    if (currentRadius <= 0) return;

    final glow = Paint()
      ..color = color.withValues(alpha: 0.12 * progress)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 11
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);

    canvas.drawCircle(center, currentRadius, glow);

    final ring = Paint()
      ..color = color.withValues(alpha: 0.24 * progress)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    canvas.drawCircle(center, currentRadius + 20, ring);

    // Small glowing particles around the OTP ring.

    for (int i = 0; i < 18; i++) {
      final angle = i * math.pi * 2 / 18 + pulse * 0.35;

      final distance =
          currentRadius + 24 + math.sin(i * 1.7 + pulse * math.pi) * 5;

      final position = Offset(
        center.dx + math.cos(angle) * distance,

        center.dy + math.sin(angle) * distance,
      );

      final particle = Paint()
        ..color = color.withValues(alpha: progress * (0.30 + pulse * 0.45));

      canvas.drawCircle(position, i % 3 == 0 ? 2.2 : 1.1, particle);
    }
  }

  @override
  bool shouldRepaint(covariant _OtpRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.pulse != pulse ||
        oldDelegate.color != color ||
        oldDelegate.radius != radius;
  }
}
