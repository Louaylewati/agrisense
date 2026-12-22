import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/error_text.dart';
import '../../core/theme.dart';
import '../../core/validators.dart';
import '../../l10n/app_localizations.dart';
import '../../services/auth_controller.dart';
import '../../widgets/error_banner.dart';
import '../../widgets/primary_button.dart';

/// Sends Firebase's password reset email.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.initialEmail = ''});

  final String initialEmail;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _email = TextEditingController(text: widget.initialEmail);
  String? _sentTo;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final String email = _email.text.trim();
    if (await context.read<AuthController>().sendPasswordReset(email) && mounted) {
      setState(() => _sentTo = email);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    final AppPalette p = context.palette;
    final AuthController auth = context.watch<AuthController>();

    return Scaffold(
      appBar: AppBar(title: Text(l.resetTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
        children: <Widget>[
          Icon(Icons.lock_reset_rounded, size: 56, color: p.brand),
          const SizedBox(height: 16),
          Text(l.resetBody, style: TextStyle(fontSize: 14, color: p.muted, height: 1.45)),
          const SizedBox(height: 22),
          Form(
            key: _formKey,
            child: TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              textInputAction: TextInputAction.send,
              onFieldSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: l.emailLabel,
                prefixIcon: const Icon(Icons.mail_outline_rounded, size: 20),
              ),
              validator: Validators(l).email,
            ),
          ),
          const SizedBox(height: 16),
          // The confirmation fades in where the error would be.
          AnimatedOpacity(
            opacity: _sentTo == null ? 0 : 1,
            duration: const Duration(milliseconds: 400),
            child: _sentTo == null
                ? const SizedBox.shrink()
                : Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: p.success.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: p.success.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: <Widget>[
                        Icon(Icons.mark_email_read_outlined, color: p.success),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(l.resetSent(_sentTo!), style: TextStyle(color: p.ink)),
                        ),
                      ],
                    ),
                  ),
          ),
          if (auth.failure != null && _sentTo == null)
            ErrorBanner(message: authErrorText(l, auth.failure!)),
          const SizedBox(height: 18),
          PrimaryButton(
            label: l.resetSend,
            icon: Icons.send_rounded,
            loading: auth.busy,
            onPressed: _submit,
          ),
          const SizedBox(height: 10),
          TextButton(
            onPressed: () {
              auth.clearError();
              Navigator.of(context).pop();
            },
            child: Text(l.backToSignIn),
          ),
        ],
      ),
    );
  }
}
