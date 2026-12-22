import 'package:flutter/material.dart';

import '../core/formatters.dart';
import '../core/theme.dart';
import '../l10n/app_localizations.dart';
import '../models/submission.dart';
import 'authenticated_image.dart';
import 'status_chip.dart';

/// Compact submission summary used in the dashboard and history lists.
class SubmissionCard extends StatelessWidget {
  const SubmissionCard({super.key, required this.submission, this.onTap});

  final Submission submission;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    final AppPalette p = context.palette;
    final String? label = submission.label;
    final String summary;
    if (submission.verifiedLabel != null) {
      summary = l.cardVerified(submission.verifiedLabel!);
    } else if (label != null) {
      summary = l.cardPrediction(label, formatPercent(context, submission.diagnosis!.confidence));
    } else if (submission.modelFailed) {
      summary = l.cardDelayed;
    } else {
      summary = l.cardAnalysing;
    }

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: p.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              // Flies to the large photo on the detail screen.
              Hero(
                tag: submission.heroTag,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 60,
                    height: 60,
                    child: AuthenticatedImage(url: submission.imageUrl),
                  ),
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
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14.5,
                              color: p.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        StatusChip(status: submission.status),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      summary,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: p.muted, height: 1.35),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '#${submission.id} · ${timeAgo(context, submission.submittedAt)}',
                      style: TextStyle(fontSize: 11.5, color: p.muted),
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
