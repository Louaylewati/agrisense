import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_config.dart';
import '../../core/error_text.dart';
import '../../core/validators.dart';
import '../../l10n/app_localizations.dart';
import '../../services/auth_controller.dart';
import '../../widgets/auth_header_actions.dart';
import '../../widgets/brand_header.dart';
import '../../widgets/error_banner.dart';
import '../../widgets/primary_button.dart';
import 'login_screen.dart';

/// Creates the farmer's account: Firebase Authentication first, the profile
/// in Cloud Firestore, then the AgriSense server's own account.
class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _name = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _confirm = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final AuthController auth = context.read<AuthController>()..clearError();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    _leaveWhen(await auth.signUp(
      fullName: _name.text,
      email: _email.text,
      password: _password.text,
    ));
  }

  Future<void> _google() async {
    _leaveWhen(await context.read<AuthController>().signInWithGoogle());
  }

  /// Signed in: the gate underneath now shows the app.
  void _leaveWhen(bool signedIn) {
    if (signedIn && mounted) {
      Navigator.of(context).popUntil((Route<dynamic> route) => route.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    final Validators validators = Validators(l);
    final AuthController auth = context.watch<AuthController>();

    return Scaffold(
      body: SingleChildScrollView(
        child: Column(
          children: <Widget>[
            BrandHeader(subtitle: l.signupSubtitle, trailing: const AuthHeaderActions()),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 22, 24, 32),
              child: Form(
                key: _formKey,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      TextFormField(
                        controller: _name,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        autofillHints: const <String>[AutofillHints.name],
                        decoration: InputDecoration(
                          labelText: l.fullNameLabel,
                          prefixIcon: const Icon(Icons.badge_outlined, size: 20),
                        ),
                        validator: validators.name,
                      ),
                      const SizedBox(height: 14),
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
                        textInputAction: TextInputAction.next,
                        autofillHints: const <String>[AutofillHints.newPassword],
                        decoration: InputDecoration(
                          labelText: l.passwordLabel,
                          helperText: l.passwordHelper(AppConfig.minPasswordLength),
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
                        validator: validators.newPassword,
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _confirm,
                        obscureText: _obscure,
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _submit(),
                        decoration: InputDecoration(
                          labelText: l.confirmPasswordLabel,
                          prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
                        ),
                        validator: validators.confirmPassword(() => _password.text),
                      ),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 200),
                        child: auth.failure == null
                            ? const SizedBox(width: double.infinity, height: 22)
                            : Padding(
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                child: ErrorBanner(message: authErrorText(l, auth.failure!)),
                              ),
                      ),
                      PrimaryButton(
                        label: l.createAccount,
                        icon: Icons.person_add_alt_1_rounded,
                        loading: auth.busy,
                        onPressed: _submit,
                      ),
                      const SizedBox(height: 12),
                      GoogleButton(
                        label: l.continueWithGoogle,
                        onPressed: auth.busy ? null : _google,
                      ),
                      const SizedBox(height: 14),
                      Center(
                        child: TextButton(
                          onPressed: auth.busy
                              ? null
                              : () {
                                  auth.clearError();
                                  Navigator.of(context).pop();
                                },
                          child: Text(l.haveAccount),
                        ),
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
