import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/delfan_theme.dart';
import '../shell/app_state_controller.dart';

class LoginDialog extends StatefulWidget {
  const LoginDialog({super.key});

  @override
  State<LoginDialog> createState() => _LoginDialogState();
}

class _LoginDialogState extends State<LoginDialog> {
  final TextEditingController _phoneCtrl = TextEditingController();
  final TextEditingController _passCtrl = TextEditingController();
  bool _submitting = false;
  String? _localError;

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final controller = context.read<AppStateController>();
    setState(() {
      _submitting = true;
      _localError = null;
    });
    final ok = await controller.login(_phoneCtrl.text, _passCtrl.text);
    if (!mounted) return;
    setState(() {
      _submitting = false;
      if (!ok) {
        _localError = controller.errorMessage;
      }
    });
    if (ok) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.watch<AppStateController>().strings;

    return AlertDialog(
      backgroundColor: DelfanColors.surface,
      title: Text(strings.login),
      content: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                strings.loginDialogHint,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: DelfanColors.textSecondary,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('login_phone_field'),
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: strings.phoneLabel,
                  prefixIcon: const Icon(Icons.phone_android_rounded),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('login_password_field'),
                controller: _passCtrl,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: strings.passwordLabel,
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                ),
                onSubmitted: (_) => _submit(),
              ),
              if (_localError != null) ...[
                const SizedBox(height: 12),
                Text(
                  _localError!,
                  style: const TextStyle(
                    color: DelfanColors.danger,
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
          child: Text(strings.cancel),
        ),
        FilledButton(
          key: const ValueKey('login_submit_btn'),
          onPressed: _submitting ? null : _submit,
          child: _submitting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(strings.login),
        ),
      ],
    );
  }
}
