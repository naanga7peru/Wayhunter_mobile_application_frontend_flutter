
import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/features/auth/data/identity_api.dart';
import 'package:wayhunter_mobile/features/auth/presentation/auth_form.dart';
import 'package:wayhunter_mobile/features/auth/presentation/auth_visuals.dart';

// =====================================================
// FORGOT PASSWORD SCREEN
// =====================================================

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({
    super.key,
    required this.api,
    required this.onContinue,
  });

  final IdentityApi api;
  final ValueChanged<String> onContinue;

  @override
  State<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState
    extends State<ForgotPasswordScreen> {

  final _email = TextEditingController();

  String? _submittedEmail;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_submittedEmail case final email?) {
      return CheckYourEmailScreen(
        email: email,
        onContinue: () => widget.onContinue(email),
      );
    }

    return AuthForm(
      title: 'Forgot Password',

      subtitle:
      'Enter your email to receive password reset instructions.',

      submitLabel: 'Send reset instructions',

      fields: [
            (enabled) => TextFormField(
          controller: _email,
          enabled: enabled,

          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],

          validator: validateAuthEmail,

          decoration: authInputDecoration(
            'Email address',
            Icons.mail_outline_rounded,
            hint: 'Your account email',
          ),
        ),
      ],

      onSubmit: () =>
          widget.api.forgotPassword(_email.text.trim()),

      onSuccess: () {
        setState(() {
          _submittedEmail = _email.text.trim();
        });
      },
    );
  }
}

// =====================================================
// CHECK YOUR EMAIL SCREEN
// =====================================================

class CheckYourEmailScreen extends StatelessWidget {
  const CheckYourEmailScreen({
    super.key,
    required this.email,
    required this.onContinue,
  });

  final String email;
  final VoidCallback onContinue;

  Widget _mailIcon() {
    return Center(
      child: Container(
        width: 108,
        height: 108,

        decoration: BoxDecoration(
          shape: BoxShape.circle,

          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,

            colors: [
              Colors.white,
              Color(0xFFD9F1FF),
            ],
          ),

          border: Border.all(
            color: AuthBlue.gold,
            width: 1.6,
          ),

          boxShadow: const [
            BoxShadow(
              color: Color(0x44D4AF37),
              blurRadius: 26,
              spreadRadius: 3,
            ),
          ],
        ),

        child: const Icon(
          Icons.mark_email_unread_outlined,
          size: 52,
          color: AuthBlue.blue,
        ),
      ),
    );
  }

  Widget _confirmationCard() {
    return AuthGlassCard(
      padding: const EdgeInsets.fromLTRB(
        24,
        30,
        24,
        24,
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,

        children: [
          _mailIcon(),

          const SizedBox(height: 24),

          const Text(
            'Check Your Email',
            textAlign: TextAlign.center,

            style: TextStyle(
              color: AuthBlue.navy,
              fontSize: 29,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.5,
            ),
          ),

          const SizedBox(height: 14),

          Center(
            child: Container(
              width: 65,
              height: 3,

              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),

                gradient: const LinearGradient(
                  colors: [
                    AuthBlue.gold,
                    AuthBlue.cyan,
                    AuthBlue.gold,
                  ],
                ),
              ),
            ),
          ),

          const SizedBox(height: 20),

          const Text(
            IdentityApi.recoveryConfirmation,

            textAlign: TextAlign.center,

            style: TextStyle(
              color: AuthBlue.navy,
              fontSize: 14,
              height: 1.6,
            ),
          ),

          const SizedBox(height: 18),

          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 14,
            ),

            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.7),

              borderRadius: BorderRadius.circular(14),

              border: Border.all(
                color: const Color(0xFFB9D6E6),
              ),
            ),

            child: Row(
              children: [
                const Icon(
                  Icons.mail_outline_rounded,
                  color: AuthBlue.blue,
                  size: 22,
                ),

                const SizedBox(width: 10),

                Expanded(
                  child: Text(
                    email,

                    style: const TextStyle(
                      color: AuthBlue.navy,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          AuthAnimatedPrimaryButton(
            label: 'Enter recovery token',
            onPressed: onContinue,
          ),

          const SizedBox(height: 18),

          const Text(
            'Check your inbox and spam folder.',
            textAlign: TextAlign.center,

            style: TextStyle(
              color: AuthBlue.navy,
              fontSize: 12,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion =
        MediaQuery.of(context).disableAnimations;

    return AuthBlueBackground(
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) =>
              SingleChildScrollView(
                padding: const EdgeInsets.all(22),

                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: constraints.maxHeight > 44
                        ? constraints.maxHeight - 44
                        : 0,
                  ),

                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: 440,
                      ),

                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,

                        children: [
                          Row(
                            children: [
                              IconButton.outlined(
                                tooltip: 'Back',

                                onPressed: () =>
                                    Navigator.maybePop(context),

                                style: IconButton.styleFrom(
                                  backgroundColor: Colors.white
                                      .withValues(alpha: 0.7),

                                  side: const BorderSide(
                                    color: AuthBlue.gold,
                                  ),
                                ),

                                icon: const Icon(
                                  Icons.arrow_back_rounded,
                                  color: AuthBlue.navy,
                                ),
                              ),

                              const Expanded(
                                child: AuthBrand(compact: true),
                              ),

                              const SizedBox(width: 48),
                            ],
                          ),

                          const SizedBox(height: 26),

                          TweenAnimationBuilder<double>(
                            tween: Tween<double>(
                              begin: 0,
                              end: 1,
                            ),

                            duration: reduceMotion
                                ? Duration.zero
                                : const Duration(milliseconds: 700),

                            curve: Curves.easeOutCubic,

                            builder: (context, value, child) =>
                                Opacity(
                                  opacity: value,

                                  child: Transform.translate(
                                    offset: Offset(0, 20 * (1 - value)),
                                    child: child,
                                  ),
                                ),

                            child: _confirmationCard(),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
        ),
      ),
    );
  }
}

// =====================================================
// RESET PASSWORD SCREEN
// =====================================================

class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({
    super.key,
    required this.api,
    required this.email,
    required this.onReset,
  });

  final IdentityApi api;

  final String email;

  final VoidCallback onReset;

  @override
  State<ResetPasswordScreen> createState() =>
      _ResetPasswordScreenState();
}

class _ResetPasswordScreenState
    extends State<ResetPasswordScreen> {

  final _token = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();

  bool _showPassword = false;
  bool _showConfirmation = false;

  @override
  void dispose() {
    _token.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AuthForm(
    title: 'Reset Password',

    subtitle: 'Choose a new password for this account.',

    submitLabel: 'Reset Password',

    fields: [
          (enabled) => TextFormField(
        controller: _token,
        enabled: enabled,
        obscureText: true,

        validator: (value) =>
        value?.trim().isNotEmpty == true
            ? null
            : 'Enter your recovery token',

        decoration: authInputDecoration(
          'Recovery token',
          Icons.key_rounded,
          hint: 'Enter reset code',
        ),
      ),

          (enabled) => TextFormField(
        controller: _password,
        enabled: enabled,

        obscureText: !_showPassword,
        autofillHints: const [AutofillHints.newPassword],

        autocorrect: false,
        enableSuggestions: false,

        validator: (value) =>
        (value?.length ?? 0) >= 8
            ? null
            : 'Use at least 8 characters',

        decoration: authInputDecoration(
          'New password',
          Icons.lock_outline_rounded,
          hint: 'Enter password',

          suffix: IconButton(
            tooltip: _showPassword
                ? 'Hide password'
                : 'Show password',

            onPressed: enabled
                ? () => setState(
                  () => _showPassword = !_showPassword,
            )
                : null,

            icon: Icon(
              _showPassword
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,

              color: AuthBlue.blue,
            ),
          ),
        ),
      ),

          (enabled) => TextFormField(
        controller: _confirmation,
        enabled: enabled,

        obscureText: !_showConfirmation,

        autocorrect: false,
        enableSuggestions: false,

        validator: (value) =>
        value == _password.text
            ? null
            : 'Passwords do not match',

        decoration: authInputDecoration(
          'Confirm password',
          Icons.lock_outline_rounded,
          hint: 'Repeat password',

          suffix: IconButton(
            tooltip: _showConfirmation
                ? 'Hide confirmation password'
                : 'Show confirmation password',

            onPressed: enabled
                ? () => setState(
                  () => _showConfirmation =
              !_showConfirmation,
            )
                : null,

            icon: Icon(
              _showConfirmation
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,

              color: AuthBlue.blue,
            ),
          ),
        ),
      ),
    ],

    onSubmit: () => widget.api.resetPassword(
      widget.email,
      _token.text.trim(),
      _password.text,
      _confirmation.text,
    ),

    onSuccess: widget.onReset,

    errorMessage: (error) => switch (error) {
      ApiException(statusCode: 400) =>
      'The recovery token is invalid or expired.',

      _ => authErrorMessage(error),
    },
  );
}
