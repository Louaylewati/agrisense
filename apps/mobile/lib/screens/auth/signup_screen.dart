import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_config.dart';
import '../../core/validators.dart';
import '../../services/auth_controller.dart';
import '../../widgets/brand_header.dart';
import '../../widgets/error_banner.dart';
import '../../widgets/primary_button.dart';

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _name = TextEditingController();
  final TextEditingController _username = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _confirm = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final AuthController auth = context.read<AuthController>()..clearError();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final bool ok = await auth.signup(
      username: _username.text,
      fullName: _name.text,
      email: _email.text,
      password: _password.text,
    );
    if (ok && mounted) {
      Navigator.of(context).popUntil((Route<dynamic> route) => route.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AuthController auth = context.watch<AuthController>();
    final Map<String, String> serverErrors = auth.fieldErrors;
    // Field errors appear under their field; anything else goes in the banner.
    final String? bannerError = auth.error != null && serverErrors.isEmpty ? auth.error : null;

    return Scaffold(
      body: SingleChildScrollView(
        child: Column(
          children: <Widget>[
            const BrandHeader(subtitle: 'Create your farmer account'),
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
                          labelText: 'Full name',
                          prefixIcon: const Icon(Icons.badge_outlined, size: 20),
                          errorText: serverErrors['first_name'],
                        ),
                        validator: validateName,
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _username,
                        textInputAction: TextInputAction.next,
                        autocorrect: false,
                        autofillHints: const <String>[AutofillHints.newUsername],
                        decoration: InputDecoration(
                          labelText: 'Username',
                          prefixIcon: const Icon(Icons.person_outline_rounded, size: 20),
                          errorText: serverErrors['username'],
                        ),
                        validator: validateUsername,
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autocorrect: false,
                        autofillHints: const <String>[AutofillHints.email],
                        decoration: InputDecoration(
                          labelText: 'Email',
                          prefixIcon: const Icon(Icons.mail_outline_rounded, size: 20),
                          errorText: serverErrors['email'],
                        ),
                        validator: validateEmail,
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _password,
                        obscureText: _obscure,
                        textInputAction: TextInputAction.next,
                        autofillHints: const <String>[AutofillHints.newPassword],
                        decoration: InputDecoration(
                          labelText: 'Password',
                          helperText: 'At least ${AppConfig.minPasswordLength} characters, not only numbers',
                          errorText: serverErrors['password'],
                          errorMaxLines: 3,
                          prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
                          suffixIcon: IconButton(
                            tooltip: _obscure ? 'Show password' : 'Hide password',
                            onPressed: () => setState(() => _obscure = !_obscure),
                            icon: Icon(
                              _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                              size: 20,
                            ),
                          ),
                        ),
                        validator: validateNewPassword,
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _confirm,
                        obscureText: _obscure,
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _submit(),
                        decoration: const InputDecoration(
                          labelText: 'Confirm password',
                          prefixIcon: Icon(Icons.lock_outline_rounded, size: 20),
                        ),
                        validator: (String? value) =>
                            value != _password.text ? 'Passwords do not match' : null,
                      ),
                      if (bannerError != null) ...<Widget>[
                        const SizedBox(height: 14),
                        ErrorBanner(message: bannerError),
                      ],
                      const SizedBox(height: 22),
                      PrimaryButton(
                        label: 'Create account',
                        icon: Icons.person_add_alt_1_rounded,
                        loading: auth.busy,
                        onPressed: _submit,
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
                          child: const Text('I already have an account'),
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
