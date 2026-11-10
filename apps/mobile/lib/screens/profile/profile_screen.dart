import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_config.dart';
import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../core/validators.dart';
import '../../models/app_user.dart';
import '../../services/auth_controller.dart';
import '../../services/review_controller.dart';
import '../../widgets/labeled_dropdown.dart';
import '../../widgets/primary_button.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  String? _region;

  @override
  void initState() {
    super.initState();
    final AppUser? user = context.read<AuthController>().user;
    _name = TextEditingController(text: user?.fullName ?? '');
    _phone = TextEditingController(text: user?.phone ?? '');
    _region = user?.region;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_region == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select your region.')),
      );
      return;
    }

    final AuthController auth = context.read<AuthController>();
    final bool ok = await auth.updateProfile(
      fullName: _name.text,
      phone: _phone.text,
      region: _region!,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(ok ? 'Profile updated.' : 'Could not update profile.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AuthController auth = context.watch<AuthController>();
    final ReviewController reviews = context.watch<ReviewController>();
    final AppUser? user = auth.user;

    if (user == null) {
      return const Center(child: Text('Not signed in'));
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
      children: <Widget>[
        Center(
          child: Column(
            children: <Widget>[
              CircleAvatar(
                radius: 38,
                backgroundColor: AppColors.primary.withValues(alpha: 0.12),
                child: Text(
                  user.initials,
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                user.fullName,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                user.email,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  user.role == 'farmer'
                      ? 'Farmer account'
                      : '${user.role[0].toUpperCase()}${user.role.substring(1)} account',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Row(
          children: <Widget>[
            _MiniStat(label: 'Requests', value: '${reviews.total}'),
            const SizedBox(width: 10),
            _MiniStat(
              label: 'Member since',
              value: formatDate(user.createdAt),
              wide: true,
            ),
          ],
        ),
        const SizedBox(height: 24),
        const _SectionTitle('Account details'),
        const SizedBox(height: 10),
        Form(
          key: _formKey,
          child: Column(
            children: <Widget>[
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Full name',
                  prefixIcon: Icon(Icons.person_outline_rounded, size: 20),
                ),
                validator: validateName,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Phone',
                  prefixIcon: Icon(Icons.phone_outlined, size: 20),
                ),
                validator: validatePhone,
              ),
              const SizedBox(height: 12),
              LabeledDropdown(
                label: 'Region',
                icon: Icons.place_outlined,
                value: _region,
                items: AppConfig.regions,
                onChanged: (String? value) => setState(() => _region = value),
              ),
              const SizedBox(height: 12),
              TextFormField(
                initialValue: user.email,
                readOnly: true,
                enabled: false,
                decoration: const InputDecoration(
                  labelText: 'Email (used to sign in)',
                  prefixIcon: Icon(Icons.mail_outline_rounded, size: 20),
                ),
              ),
              const SizedBox(height: 16),
              PrimaryButton(
                label: 'Save changes',
                icon: Icons.save_outlined,
                loading: auth.busy,
                onPressed: auth.busy ? null : _save,
              ),
            ],
          ),
        ),
        const SizedBox(height: 26),
        const _SectionTitle('App & connection'),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            children: <Widget>[
              _InfoRow(
                icon: Icons.dns_outlined,
                label: 'Backend',
                value: AppConfig.usesBackend ? AppConfig.apiBaseUrl : 'Local demo data',
              ),
              const Divider(height: 1, indent: 14, endIndent: 14),
              _InfoRow(
                icon: Icons.memory_rounded,
                label: 'ML service',
                value: AppConfig.usesMl ? AppConfig.mlEndpoint : 'Not configured',
              ),
              const Divider(height: 1, indent: 14, endIndent: 14),
              const _InfoRow(
                icon: Icons.info_outline_rounded,
                label: 'Version',
                value: '${AppConfig.appName} ${AppConfig.appVersion}',
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        OutlinedButton.icon(
          onPressed: () => context.read<AuthController>().logout(),
          icon: const Icon(Icons.logout_rounded, size: 20),
          label: const Text('Sign out'),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.danger,
            side: const BorderSide(color: AppColors.danger),
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'AgriSense — final-year capstone project. AI diagnoses are decision '
          'support and do not replace an agronomist\'s assessment.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 10.5, color: AppColors.muted, height: 1.4),
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: AppColors.ink,
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.label,
    required this.value,
    this.wide = false,
  });

  final String label;
  final String value;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      flex: wide ? 2 : 1,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              label,
              style: const TextStyle(fontSize: 11, color: AppColors.muted),
            ),
            const SizedBox(height: 3),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 18, color: AppColors.muted),
          const SizedBox(width: 10),
          Text(
            label,
            style: const TextStyle(fontSize: 12.5, color: AppColors.ink),
          ),
          const Spacer(),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
            ),
          ),
        ],
      ),
    );
  }
}
