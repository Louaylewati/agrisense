import 'package:flutter/material.dart';

import '../core/formatters.dart';
import '../core/theme.dart';
import '../models/submission.dart';
import 'authenticated_image.dart';
import 'status_chip.dart';

/// Compact submission summary used in the dashboard, history and chat lists.
class SubmissionCard extends StatelessWidget {
  const SubmissionCard({super.key, required this.submission, this.onTap, this.trailingIcon});

  final Submission submission;
  final VoidCallback? onTap;

  /// Shown instead of the status chip, e.g. a chat icon in the conversations list.
  final IconData? trailingIcon;

  @override
  Widget build(BuildContext context) {
    final String? label = submission.label;
    final String summary;
    if (submission.verifiedLabel != null) {
      summary = 'Verified by an agronomist: ${submission.verifiedLabel}';
    } else if (label != null) {
      summary = '$label · ${(submission.diagnosis!.confidence * 100).toStringAsFixed(1)}% confidence';
    } else if (submission.modelFailed) {
      summary = 'Analysis delayed — an agronomist can still review it';
    } else {
      summary = 'The model is analysing your photo…';
    }

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 60,
                  height: 60,
                  child: AuthenticatedImage(url: submission.imageUrl),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            submission.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14.5,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (trailingIcon != null)
                          Icon(trailingIcon, size: 20, color: AppColors.primary)
                        else
                          StatusChip(status: submission.status),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      summary,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.muted,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '#${submission.id} · ${timeAgo(submission.submittedAt)}',
                      style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
