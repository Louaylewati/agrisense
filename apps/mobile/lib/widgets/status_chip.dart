import 'package:flutter/material.dart';

import '../core/formatters.dart';
import '../core/theme.dart';
import '../models/submission.dart';

/// Coloured pill reflecting a request's review status.
class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (Color color, IconData icon) = switch (status) {
      SubmissionStatus.submitted => (AppColors.warning, Icons.schedule_rounded),
      SubmissionStatus.diagnosed => (AppColors.info, Icons.auto_awesome_rounded),
      SubmissionStatus.reviewed => (AppColors.success, Icons.verified_rounded),
      SubmissionStatus.closed => (AppColors.muted, Icons.inventory_2_outlined),
      _ => (AppColors.muted, Icons.help_outline_rounded),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(
            statusLabel(status),
            style: TextStyle(
              color: color,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
