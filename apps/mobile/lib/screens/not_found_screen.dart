import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../widgets/empty_state.dart';

/// Fallback for an unknown route name.
class NotFoundScreen extends StatelessWidget {
  const NotFoundScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(),
      body: EmptyState(
        icon: Icons.explore_off_outlined,
        title: l.errorNotFound,
        message: '',
        actionLabel: MaterialLocalizations.of(context).backButtonTooltip,
        onAction: () => Navigator.of(context).popUntil((Route<dynamic> r) => r.isFirst),
      ),
    );
  }
}
