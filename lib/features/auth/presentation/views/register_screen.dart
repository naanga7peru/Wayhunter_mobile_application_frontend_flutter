
import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/features/auth/presentation/auth_form.dart';
import 'package:wayhunter_mobile/features/auth/presentation/auth_visuals.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({
    super.key,
    this.onSubmit,
    this.onRegistered,
  });

  final Future<void> Function(
      String displayName,
      String email,
      String password,
      String confirmPassword,
      )? onSubmit;

  final ValueChanged<String>? onRegistered;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();

  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  bool _busy = false;
  bool _showPassword = false;
  bool _showConfirm = false;

  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;

    FocusScope.of(context).unfocus();

    final submit = widget.onSubmit;

    if (submit == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Registration API not connected yet.'),
        ),
      );

      return;
    }

    final email = _email.text.trim();

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await submit(
        _name.text.trim(),
        email,
        _password.text,
        _confirm.text,
      );

      if (mounted) {
        _password.clear();
        _confirm.clear();

        widget.onRegistered?.call(email);
      }
    } catch (error) {
      if (mounted) {
        setState(() => _error = authErrorMessage(error));
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Widget _field(
      String label,
      String hint,
      IconData icon,
      TextEditingController controller,
      String? Function(String?) validator, {
        bool obscure = false,
        VoidCallback? toggle,
        TextInputType? keyboardType,
      }) => TextFormField(
    controller: controller,
    enabled: !_busy,
    validator: validator,
    keyboardType: keyboardType,
    obscureText: obscure,

    decoration: authInputDecoration(
      label,
      icon,
      hint: hint,

      suffix: toggle == null
          ? null
          : IconButton(
        tooltip: obscure
            ? 'Show password'
            : 'Hide password',

        onPressed: _busy ? null : toggle,

        icon: Icon(
          obscure
              ? Icons.visibility_outlined
              : Icons.visibility_off_outlined,
          color: AuthBlue.blue,
        ),
      ),
    ),
  );

  Widget _header() => Row(
    children: [
      IconButton.outlined(
        tooltip: 'Back to Sign In',
        onPressed: () => Navigator.maybePop(context),

        style: IconButton.styleFrom(
          backgroundColor: Colors.white.withValues(alpha: 0.7),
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
  );

  Widget _heading() => Column(
    children: [
      const Text(
        'Create Account',
        textAlign: TextAlign.center,

        style: TextStyle(
          color: AuthBlue.navy,
          fontSize: 30,
          fontWeight: FontWeight.w900,
          letterSpacing: -0.6,
        ),
      ),

      const SizedBox(height: 10),

      Container(
        width: 62,
        height: 3,

        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),

          gradient: const LinearGradient(
            colors: [
              AuthBlue.gold,
              AuthBlue.cyan,
              AuthBlue.gold,
            ],
          ),
        ),
      ),

      const SizedBox(height: 12),

      const Text(
        'Create your Wayhunter account.',
        textAlign: TextAlign.center,

        style: TextStyle(
          color: AuthBlue.navy,
          fontSize: 14,
          height: 1.4,
        ),
      ),
    ],
  );

  Widget _registerCard() => AuthGlassCard(
    padding: const EdgeInsets.all(20),

    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,

      children: [
        _heading(),

        const SizedBox(height: 24),

        _field(
          'Full name',
          'Your name',
          Icons.person_outline_rounded,
          _name,

              (value) {
            final name = value?.trim() ?? '';

            if (name.isEmpty) {
              return 'Name is required';
            }

            return name.length > 200
                ? 'Name is too long'
                : null;
          },
        ),

        const SizedBox(height: 14),

        _field(
          'Email address',
          'Your email',
          Icons.mail_outline_rounded,
          _email,
          validateAuthEmail,
          keyboardType: TextInputType.emailAddress,
        ),

        const SizedBox(height: 14),

        _field(
          'Password',
          'Create password',
          Icons.lock_outline_rounded,
          _password,

              (value) => (value?.length ?? 0) >= 8
              ? null
              : 'Use at least 8 characters',

          obscure: !_showPassword,

          toggle: () => setState(
                () => _showPassword = !_showPassword,
          ),
        ),

        const SizedBox(height: 14),

        _field(
          'Confirm password',
          'Repeat password',
          Icons.lock_outline_rounded,
          _confirm,

              (value) {
            if (value?.isNotEmpty != true) {
              return 'Confirm your password';
            }

            return value == _password.text
                ? null
                : 'Passwords do not match';
          },

          obscure: !_showConfirm,

          toggle: () => setState(
                () => _showConfirm = !_showConfirm,
          ),
        ),

        if (_error case final message?) ...[
          const SizedBox(height: 14),

          AuthFeedback(message),
        ],

        const SizedBox(height: 24),

        AuthAnimatedPrimaryButton(
          label: _busy
              ? 'Creating account...'
              : 'Create Account',

          loading: _busy,

          onPressed: _busy ? null : _submit,
        ),

        const SizedBox(height: 18),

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

        const SizedBox(height: 6),

        TextButton(
          onPressed: () => Navigator.maybePop(context),

          child: const Text(
            'Already have an account? Sign In',
            textAlign: TextAlign.center,

            style: TextStyle(
              color: AuthBlue.blue,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AuthBlue.pale,

    body: AuthBlueBackground(
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            keyboardDismissBehavior:
            ScrollViewKeyboardDismissBehavior.onDrag,

            padding: const EdgeInsets.fromLTRB(
              20,
              12,
              20,
              24,
            ),

            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxHeight > 36
                    ? constraints.maxHeight - 36
                    : 0,
              ),

              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: 440,
                  ),

                  child: Form(
                    key: _form,

                    autovalidateMode:
                    AutovalidateMode.onUserInteraction,

                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,

                      children: [
                        _header(),

                        const SizedBox(height: 20),

                        TweenAnimationBuilder<double>(
                          tween: Tween<double>(begin: 0, end: 1),

                          duration: MediaQuery.of(context)
                              .disableAnimations
                              ? Duration.zero
                              : const Duration(milliseconds: 700),

                          curve: Curves.easeOutCubic,

                          builder: (context, value, child) => Opacity(
                            opacity: value,

                            child: Transform.translate(
                              offset: Offset(0, 18 * (1 - value)),
                              child: child,
                            ),
                          ),

                          child: _registerCard(),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
