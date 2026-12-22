import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/error_text.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../l10n/app_localizations.dart';
import '../../models/app_user.dart';
import '../../models/submission.dart';
import '../../services/auth_controller.dart';
import '../../services/submission_controller.dart';
import '../../widgets/error_banner.dart';
import '../../widgets/shell_app_bar.dart';
import '../../widgets/submission_card.dart';

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key, required this.onNewRequest, required this.onViewHistory});

  final VoidCallback onNewRequest;
  final VoidCallback onViewHistory;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    final AppPalette p = context.palette;
    final AppUser? user = context.watch<AuthController>().user;
    final SubmissionController submissions = context.watch<SubmissionController>();
    final List<Submission> recent = submissions.submissions.take(3).toList();

    return Scaffold(
      appBar: ShellAppBar(
        title: Row(
          children: <Widget>[
            Icon(Icons.eco_rounded, color: p.brand, size: 24),
            const SizedBox(width: 8),
            Text(l.appName),
          ],
        ),
        actions: <Widget>[
          IconButton(
            tooltip: l.navNewCheck,
            onPressed: onNewRequest,
            icon: const Icon(Icons.add_a_photo_outlined),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: submissions.load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        l.helloName(_firstName(user?.displayName) ?? l.farmerFallback),
                        style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: p.ink),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        user?.email ?? '',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, color: p.muted),
                      ),
                    ],
                  ),
                ),
                CircleAvatar(
                  radius: 23,
                  backgroundColor: p.brand.withValues(alpha: 0.14),
                  child: Text(
                    user?.initials ?? '?',
                    style: TextStyle(color: p.brand, fontWeight: FontWeight.w700, fontSize: 16),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            _CheckCropCard(onTap: onNewRequest),
            if (submissions.failure != null) ...<Widget>[
              const SizedBox(height: 14),
              ErrorBanner(
                message: apiErrorText(l, submissions.failure!),
                onRetry: submissions.load,
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                _StatCard(
                  label: l.statSubmitted,
                  value: submissions.total,
                  icon: Icons.assignment_outlined,
                  color: p.info,
                ),
                const SizedBox(width: 10),
                _StatCard(
                  label: l.statAnalysing,
                  value: submissions.awaitingCount,
                  icon: Icons.schedule_rounded,
                  color: p.warning,
                ),
                const SizedBox(width: 10),
                _StatCard(
                  label: l.statReviewed,
                  value: submissions.reviewedCount,
                  icon: Icons.verified_rounded,
                  color: p.success,
                ),
              ],
            ),
            const SizedBox(height: 24),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    l.recentSubmissions,
                    style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: p.ink),
                  ),
                ),
                if (submissions.submissions.isNotEmpty)
                  TextButton(onPressed: onViewHistory, child: Text(l.viewAll)),
              ],
            ),
            const SizedBox(height: 6),
            if (submissions.loading && !submissions.loaded)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (recent.isEmpty)
              _EmptyRecent(onTap: onNewRequest)
            else
              ...recent.map(
                (Submission submission) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: SubmissionCard(
                    submission: submission,
                    // Opens inside this tab: back returns here, not to another tab.
                    onTap: () => Navigator.of(context).pushNamed(
                      Routes.requestDetail,
                      arguments: RequestDetailArgs(submission.id),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 14),
            const _ExpertHint(),
          ],
        ),
      ),
    );
  }

  String? _firstName(String? fullName) {
    final String name = (fullName ?? '').trim();
    if (name.isEmpty) return null;
    return name.split(RegExp(r'\s+')).first;
  }
}

class _CheckCropCard extends StatelessWidget {
  const _CheckCropCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: <Color>[AppColors.primaryDark, AppColors.primary, AppColors.accent],
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.25),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.camera_alt_rounded, color: Colors.white, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  l.checkCropTitle,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            l.checkCropBody,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.92),
              fontSize: 13,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onTap,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: AppColors.primaryDark,
              minimumSize: const Size(0, 46),
              padding: const EdgeInsets.symmetric(horizontal: 18),
            ),
            icon: const Icon(Icons.add_a_photo_outlined, size: 20),
            label: Text(l.startReview),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final int value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    final bool active = value > 0;
    return Expanded(
      // Tints itself in its colour once there is something to count.
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        decoration: BoxDecoration(
          color: active ? color.withValues(alpha: 0.1) : p.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: active ? color.withValues(alpha: 0.45) : p.border),
        ),
        child: Column(
          children: <Widget>[
            Icon(icon, color: color, size: 20),
            const SizedBox(height: 6),
            Text(
              '$value',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: p.ink),
            ),
            const SizedBox(height: 1),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: p.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyRecent extends StatelessWidget {
  const _EmptyRecent({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    final AppPalette p = context.palette;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.border),
      ),
      child: Column(
        children: <Widget>[
          Icon(Icons.spa_outlined, size: 32, color: p.muted),
          const SizedBox(height: 8),
          Text(
            l.noSubmissionsTitle,
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.ink),
          ),
          const SizedBox(height: 2),
          Text(
            l.noSubmissionsRecent,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: p.muted),
          ),
          const SizedBox(height: 10),
          TextButton(onPressed: onTap, child: Text(l.checkCropNow)),
        ],
      ),
    );
  }
}

class _ExpertHint extends StatelessWidget {
  const _ExpertHint();

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.info.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.info.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.support_agent_rounded, color: p.info, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              AppLocalizations.of(context).expertHint,
              style: TextStyle(fontSize: 12.5, color: p.ink, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}
