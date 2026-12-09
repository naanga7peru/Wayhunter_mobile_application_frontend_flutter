import 'package:flutter/material.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/features/auth/presentation/auth_visuals.dart';
import 'package:wayhunter_mobile/features/profile/data/my_password_api.dart';

class PasswordChangeScreen extends StatefulWidget {
  const PasswordChangeScreen({super.key, required this.api});
  final MyPasswordApi api;
  @override
  State<PasswordChangeScreen> createState() => _PasswordChangeScreenState();
}

class _PasswordChangeScreenState extends State<PasswordChangeScreen> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() { _saving = true; _error = null; });
    try {
      await widget.api.change(_current.text, _next.text, _confirm.text);
      if (mounted) Navigator.of(context).pop();
    } on ApiException catch (error) {
      if (mounted) {
        setState(() => _error = switch (error.kind) {
        ApiError.rejected => 'Check your current password and try again.',
        ApiError.network || ApiError.timeout =>
            'The update could not be confirmed. Sign in again before retrying.',
        _ => 'Could not update password. Try again.',
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(body: AuthBlueBackground(
    child: SafeArea(child: Padding(padding: const EdgeInsets.all(20),
      child: Form(key: _form, child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [IconButton(onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.arrow_back)),
              const Expanded(child: AuthBrand(compact: true))]),
          const SizedBox(height: 25),
          const Text('Security and password', style: TextStyle(
              color: AuthBlue.navy, fontSize: 27, fontWeight: FontWeight.w900)),
          const SizedBox(height: 18),
          AuthGlassCard(child: Column(children: [
            for (final (label, controller) in [
              ('Current password', _current), ('New password', _next),
              ('Confirm password', _confirm),
            ]) Padding(padding: const EdgeInsets.only(bottom: 12),
              child: TextFormField(controller: controller, obscureText: true,
                decoration: authInputDecoration(label, Icons.lock_outline),
                validator: (value) {
                  if (value == null || value.isEmpty) return 'Required';
                  if (controller == _next && value.length < 8) {
                    return 'Use at least 8 characters';
                  }
                  if (controller == _confirm && value != _next.text) {
                    return 'Passwords do not match';
                  }
                  return null;
                }),
            ),
          ])),
          const Spacer(),
          if (_error != null) ...[Text(_error!, style: const TextStyle(color: AuthBlue.navy))],
          FilledButton(onPressed: _saving ? null : _save,
            style: authPrimaryStyle(),
            child: Text(_saving ? 'Saving…' : 'Save password')),
        ])),
    ))),
  );
}
