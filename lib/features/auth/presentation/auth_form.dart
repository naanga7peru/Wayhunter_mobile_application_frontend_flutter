import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/core/auth/session_controller.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/storage/credential_store.dart';
import 'package:wayhunter_mobile/core/theme/wayhunter_theme.dart';
import 'package:wayhunter_mobile/core/theme/wayhunter_tokens.dart';
import 'package:wayhunter_mobile/core/widgets/wayhunter_states.dart';
import 'package:wayhunter_mobile/features/auth/presentation/auth_visuals.dart';

// =====================================================
// EXISTING EMAIL VALIDATION
// =====================================================

String? validateAuthEmail(String? value) =>
    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value?.trim() ?? '')
    ? null
    : 'Enter a valid email';

// =====================================================
// EXISTING AUTHENTICATION ERROR HANDLING
// =====================================================

String authErrorMessage(Object error) => switch (error) {
  ApiException(statusCode: 429) => 'Too many requests. Wait and try again.',

  ApiException(kind: ApiError.unavailable) =>
    'Authentication is unavailable on this app configuration.',

  ApiException(kind: ApiError.network || ApiError.timeout) =>
    'Could not reach Wayhunter. Try again.',

  CredentialStorageException() => 'Could not securely save your session.',

  SessionOperationSupersededException() =>
    'Sign-in was interrupted. Try again.',

  _ => 'Could not complete the request. Try again.',
};

// =====================================================
// EXISTING AUTH SCAFFOLD
// =====================================================

class AuthDarkScaffold extends StatelessWidget {
  const AuthDarkScaffold({super.key, required this.title, required this.body});

  final String title;
  final Widget body;

  @override
  Widget build(BuildContext context) => Theme(
    data: WayhunterTheme.dark,
    child: Scaffold(
      appBar: AppBar(title: Text(title)),
      body: body,
    ),
  );
}

// =====================================================
// PREMIUM FEEDBACK MESSAGE
// =====================================================

class AuthFeedback extends StatelessWidget {
  const AuthFeedback(this.message, {super.key, this.isError = true});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final foreground = isError
        ? const Color(0xFF9B2828)
        : const Color(0xFF17566E);

    final background = isError
        ? const Color(0xFFFFEEEE)
        : const Color(0xFFEAF7FF);

    final borderColor = isError
        ? const Color(0xFFF3B8B8)
        : const Color(0xFFB5DCEB);

    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              isError
                  ? Icons.error_outline_rounded
                  : Icons.info_outline_rounded,
              color: foreground,
              size: 21,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  color: foreground,
                  fontSize: 13,
                  height: 1.45,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =====================================================
// COMMON AUTHENTICATION FORM
// =====================================================

class AuthForm extends StatefulWidget {
  const AuthForm({
    super.key,
    required this.title,
    required this.submitLabel,
    required this.fields,
    required this.onSubmit,
    required this.onSuccess,
    this.actions = const [],
    this.errorMessage = authErrorMessage,
    this.notice,
    this.subtitle,
    this.showBrand = false,
    this.primaryAction,
    this.preSubmitAction,
  });

  final String title;
  final String submitLabel;

  final List<Widget Function(bool enabled)> fields;

  final Future<void> Function() onSubmit;

  final VoidCallback onSuccess;

  final List<Widget Function(bool enabled)> actions;

  final String Function(Object error) errorMessage;

  final String? notice;
  final String? subtitle;
  final bool showBrand;

  final Widget Function(bool enabled)? primaryAction;
  final Widget Function(bool enabled)? preSubmitAction;

  @override
  State<AuthForm> createState() => _AuthFormState();
}

// =====================================================
// AUTH FORM STATE
// =====================================================

class _AuthFormState extends State<AuthForm> {
  final _form = GlobalKey<FormState>();

  bool _busy = false;
  String? _error;

  // Existing API submission and loading protection.

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) {
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await widget.onSubmit();

      if (mounted) {
        widget.onSuccess();
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = widget.errorMessage(error);
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  // ===================================================
  // ANIMATED PRIMARY BUTTON
  // ===================================================

  Widget _submitButton() {
    return AuthAnimatedPrimaryButton(
      label: widget.submitLabel,
      loading: _busy,
      onPressed: _busy ? null : _submit,
    );
  }

  // ===================================================
  // GOLD AND BLUE TITLE DIVIDER
  // ===================================================

  Widget _titleDivider() {
    return Container(
      width: 62,
      height: 3,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          colors: [AuthBlue.gold, AuthBlue.cyan, AuthBlue.blue, AuthBlue.gold],
        ),
      ),
    );
  }

  // ===================================================
  // PREMIUM CENTER HEADING
  // ===================================================

  Widget _heading() {
    final bright = AuthBrightPresentation.enabled(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          widget.title,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AuthBlue.navy,
            fontSize: bright ? 34 : 30,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.6,
            height: 1.15,
          ),
        ),

        const SizedBox(height: 11),

        _titleDivider(),

        if (widget.subtitle case final subtitle?) ...[
          const SizedBox(height: 12),

          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AuthBlue.navy,
              fontSize: bright ? 15 : 14,
              height: 1.4,
              fontWeight: bright ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ],
      ],
    );
  }

  // ===================================================
  // PREMIUM GOLD DIVIDER
  // ===================================================

  Widget _actionDivider() {
    return Container(
      height: 1,
      margin: const EdgeInsets.symmetric(vertical: 8),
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
    );
  }

  // ===================================================
  // BRAND AND BACK BUTTON
  // ===================================================

  Widget _brandHeader() {
    if (widget.showBrand) {
      return const AuthBrand();
    }

    return Row(
      children: [
        IconButton.outlined(
          tooltip: 'Back',
          onPressed: () => Navigator.maybePop(context),
          style: IconButton.styleFrom(
            foregroundColor: AuthBlue.navy,
            backgroundColor: Colors.white.withValues(alpha: 0.65),
            side: const BorderSide(color: AuthBlue.gold, width: 1.2),
          ),
          icon: const Icon(Icons.arrow_back_rounded, color: AuthBlue.navy),
        ),

        const Expanded(child: AuthBrand(compact: true)),

        const SizedBox(width: 48),
      ],
    );
  }

  // ===================================================
  // FORM CONTENT
  // ===================================================

  Widget _formCard() {
    return AuthGlassCard(
      padding: const EdgeInsets.fromLTRB(22, 26, 22, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.showBrand) _heading(),

          if (widget.notice case final notice?) ...[
            const SizedBox(height: WayhunterLayout.medium),

            AuthFeedback(notice, isError: false),
          ],

          for (final field in widget.fields) ...[
            const SizedBox(height: WayhunterLayout.medium),

            field(!_busy),
          ],

          if (_error case final message?) ...[
            const SizedBox(height: 14),

            AuthFeedback(message),
          ],

          if (widget.showBrand) ...[
            const SizedBox(height: 24),

            _submitButton(),

            if (_busy) const WayhunterLoadingView(),

            if (widget.primaryAction case final action?) ...[
              const SizedBox(height: 10),

              _actionDivider(),

              action(!_busy),
            ],

            if (widget.preSubmitAction case final action?) action(!_busy),

            for (final action in widget.actions) action(!_busy),
          ],
        ],
      ),
    );
  }

  // ===================================================
  // GLASS CARD ENTRANCE ANIMATION
  // ===================================================

  Widget _animatedFormCard() {
    final reduceMotion = MediaQuery.of(context).disableAnimations;

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 700),

      curve: Curves.easeOutCubic,

      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, 20 * (1 - value)),
            child: child,
          ),
        );
      },

      child: _formCard(),
    );
  }

  // ===================================================
  // RESPONSIVE SCREEN LAYOUT
  // ===================================================

  @override
  Widget build(BuildContext context) {
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;

    return AuthBlueBackground(
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,

              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),

              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight > 40
                      ? constraints.maxHeight - 40
                      : 0,
                ),

                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),

                    child: Form(
                      key: _form,

                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,

                        children: [
                          _brandHeader(),

                          SizedBox(height: keyboardOpen ? 12 : 24),

                          if (!widget.showBrand) ...[
                            _heading(),

                            const SizedBox(height: 20),
                          ],

                          _animatedFormCard(),

                          if (!widget.showBrand) ...[
                            const SizedBox(height: 24),

                            if (widget.preSubmitAction case final action?)
                              action(!_busy),

                            _submitButton(),

                            if (_busy) const WayhunterLoadingView(),

                            if (widget.primaryAction case final action?)
                              action(!_busy),

                            for (final action in widget.actions) action(!_busy),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
