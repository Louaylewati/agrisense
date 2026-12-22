import 'package:flutter/material.dart';

import '../core/formatters.dart';
import '../core/theme.dart';
import '../l10n/app_localizations.dart';
import '../models/submission.dart';

/// Coloured pill reflecting a request's review status.
class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    final (Color color, IconData icon) = switch (status) {
      SubmissionStatus.submitted => (p.warning, Icons.schedule_rounded),
      SubmissionStatus.diagnosed => (p.info, Icons.auto_awesome_rounded),
      SubmissionStatus.reviewed => (p.success, Icons.verified_rounded),
      SubmissionStatus.closed => (p.muted, Icons.inventory_2_outlined),
      _ => (p.muted, Icons.help_outline_rounded),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(
            statusLabel(AppLocalizations.of(context), status),
            style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
