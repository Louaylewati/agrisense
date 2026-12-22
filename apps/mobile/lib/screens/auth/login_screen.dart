import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/error_text.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../core/validators.dart';
import '../../l10n/app_localizations.dart';
import '../../services/auth_controller.dart';
import '../../widgets/auth_header_actions.dart';
import '../../widgets/brand_header.dart';
import '../../widgets/error_banner.dart';
import '../../widgets/primary_button.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    await context.read<AuthController>().signInWithEmail(_email.text, _password.text);
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    final AppPalette p = context.palette;
    final Validators validators = Validators(l);
    final AuthController auth = context.watch<AuthController>();

    return Scaffold(
      body: SingleChildScrollView(
        child: Column(
          children: <Widget>[
            const BrandHeader(trailing: AuthHeaderActions()),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 26, 24, 32),
              child: Form(
                key: _formKey,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Text(
                        l.loginTitle,
                        style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: p.ink),
                      ),
                      const SizedBox(height: 4),
                      Text(l.loginSubtitle, style: TextStyle(fontSize: 13.5, color: p.muted)),
                      const SizedBox(height: 22),
                      TextFormField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autocorrect: false,
                        autofillHints: const <String>[AutofillHints.email],
                        decoration: InputDecoration(
                          labelText: l.emailLabel,
                          prefixIcon: const Icon(Icons.mail_outline_rounded, size: 20),
                        ),
                        validator: validators.email,
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _password,
                        obscureText: _obscure,
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _submit(),
                        autofillHints: const <String>[AutofillHints.password],
                        decoration: InputDecoration(
                          labelText: l.passwordLabel,
                          prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
                          suffixIcon: IconButton(
                            tooltip: _obscure ? l.showPassword : l.hidePassword,
                            onPressed: () => setState(() => _obscure = !_obscure),
                            icon: Icon(
                              _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                              size: 20,
                            ),
                          ),
                        ),
                        validator: validators.passwordPresent,
                      ),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: TextButton(
                          onPressed: auth.busy
                              ? null
                              : () {
                                  auth.clearError();
                                  Navigator.of(context).pushNamed(
                                    Routes.forgotPassword,
                                    arguments: ForgotPasswordArgs(email: _email.text.trim()),
                                  );
                                },
                          child: Text(l.forgotPassword),
                        ),
                      ),
                      // Fades in, so the message does not jump onto the form.
                      AnimatedSize(
                        duration: const Duration(milliseconds: 200),
                        child: auth.failure == null
                            ? const SizedBox(width: double.infinity)
                            : Padding(
                                padding: const EdgeInsets.only(bottom: 14),
                                child: ErrorBanner(message: authErrorText(l, auth.failure!)),
                              ),
                      ),
                      const SizedBox(height: 4),
                      PrimaryButton(
                        label: l.signIn,
                        icon: Icons.login_rounded,
                        loading: auth.busy,
                        onPressed: _submit,
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: <Widget>[
                          const Expanded(child: Divider()),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Text(l.orDivider, style: TextStyle(color: p.muted)),
                          ),
                          const Expanded(child: Divider()),
                        ],
                      ),
                      const SizedBox(height: 16),
                      GoogleButton(
                        label: l.continueWithGoogle,
                        onPressed: auth.busy ? null : () => auth.signInWithGoogle(),
                      ),
                      const SizedBox(height: 20),
                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[
                          Text(l.noAccount, style: TextStyle(fontSize: 13.5, color: p.muted)),
                          TextButton(
                            onPressed: auth.busy
                                ? null
                                : () {
                                    auth.clearError();
                                    Navigator.of(context).pushNamed(Routes.signup);
                                  },
                            child: Text(l.createOne),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Continue with Google", in Google's neutral button style.
class GoogleButton extends StatelessWidget {
  const GoogleButton({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(foregroundColor: p.ink),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFFDADCE0)),
            ),
            child: const Text(
              'G',
              style: TextStyle(
                color: Color(0xFF4285F4),
                fontWeight: FontWeight.w800,
                fontSize: 13,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
