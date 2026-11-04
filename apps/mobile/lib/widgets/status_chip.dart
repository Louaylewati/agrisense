import 'package:flutter/material.dart';

import '../core/formatters.dart';
import '../core/theme.dart';
import '../models/review_request.dart';

/// Coloured pill reflecting a request's review status.
class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (Color color, IconData icon) = switch (status) {
      RequestStatus.pending => (AppColors.warning, Icons.schedule_rounded),
      RequestStatus.diagnosed => (AppColors.info, Icons.auto_awesome_rounded),
      RequestStatus.reviewed => (AppColors.success, Icons.verified_rounded),
      RequestStatus.rejected => (AppColors.danger, Icons.cancel_rounded),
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
