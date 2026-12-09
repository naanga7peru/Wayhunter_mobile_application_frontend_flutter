import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/features/auth/presentation/auth_form.dart';
import 'package:wayhunter_mobile/features/auth/presentation/auth_visuals.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({
    super.key,
    required this.onSignIn,
    required this.onSignedIn,
    required this.onRegister,
    required this.onForgotPassword,
    this.notice,
  });

  final Future<void> Function(String email, String password) onSignIn;

  final VoidCallback onSignedIn;
  final VoidCallback onRegister;
  final VoidCallback onForgotPassword;
  final String? notice;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();

  bool _showPassword = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AuthBrightPresentation(
    child: AuthForm(
      title: 'Sign In',
      subtitle: 'Welcome back to Wayhunter.',
      showBrand: true,
      submitLabel: 'Sign In',
      notice: widget.notice,

      fields: [
        (enabled) => TextFormField(
          controller: _email,
          style: const TextStyle(
            color: AuthBlue.navy,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
          enabled: enabled,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.email],
          validator: validateAuthEmail,
          decoration: _brightInputDecoration(
            'Email address',
            Icons.mail_outline_rounded,
            hint: 'Enter your email',
          ),
        ),

        (enabled) => TextFormField(
          controller: _password,
          style: const TextStyle(
            color: AuthBlue.navy,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
          enabled: enabled,
          obscureText: !_showPassword,
          autofillHints: const [AutofillHints.password],
          autocorrect: false,
          enableSuggestions: false,

          validator: (value) =>
              value?.isNotEmpty == true ? null : 'Enter your password',

          decoration: _brightInputDecoration(
            'Password',
            Icons.lock_outline_rounded,
            hint: 'Enter your password',

            suffix: IconButton(
              tooltip: _showPassword ? 'Hide password' : 'Show password',

              icon: Icon(
                _showPassword
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                color: AuthBlue.blue,
              ),

              onPressed: enabled
                  ? () => setState(() => _showPassword = !_showPassword)
                  : null,
            ),
          ),
        ),
      ],

      onSubmit: () => widget.onSignIn(_email.text.trim(), _password.text),

      onSuccess: () {
        _password.clear();

        setState(() => _showPassword = false);

        widget.onSignedIn();
      },

      errorMessage: (error) => switch (error) {
        ApiException(kind: ApiError.unauthorized) =>
          'Could not sign in with those credentials.',
        _ => authErrorMessage(error),
      },

      primaryAction: (enabled) => Column(
        children: [
          const SizedBox(height: 4),

          const Text(
            'New to Wayhunter?',
            textAlign: TextAlign.center,
            style: TextStyle(color: AuthBlue.navy, fontSize: 15),
          ),

          TextButton(
            onPressed: enabled ? widget.onRegister : null,

            child: const Text(
              'Create Account',
              style: TextStyle(
                color: AuthBlue.blue,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),

      preSubmitAction: (enabled) => Align(
        alignment: Alignment.center,

        child: TextButton(
          onPressed: enabled ? widget.onForgotPassword : null,

          child: const Text(
            'Forgot Password?',
            style: TextStyle(
              color: AuthBlue.navy,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    ),
  );
}

InputDecoration _brightInputDecoration(
  String label,
  IconData icon, {
  String? hint,
  Widget? suffix,
}) {
  final radius = BorderRadius.circular(16);

  return authInputDecoration(label, icon, hint: hint, suffix: suffix).copyWith(
    fillColor: Colors.white,
    labelStyle: const TextStyle(
      color: AuthBlue.navy,
      fontSize: 15,
      fontWeight: FontWeight.w700,
    ),
    hintStyle: const TextStyle(color: Color(0xFF536A86), fontSize: 14),
    enabledBorder: OutlineInputBorder(
      borderRadius: radius,
      borderSide: const BorderSide(color: Color(0xFF639ACD), width: 1.5),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: radius,
      borderSide: const BorderSide(color: Color(0xFFD49B00), width: 2.3),
    ),
  );
}
