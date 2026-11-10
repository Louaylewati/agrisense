import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../models/app_user.dart';
import '../../models/submission.dart';
import '../../services/auth_controller.dart';
import '../../services/submission_controller.dart';
import '../../widgets/error_banner.dart';
import '../../widgets/submission_card.dart';

class DashboardPage extends StatelessWidget {
  const DashboardPage({
    super.key,
    required this.onNewRequest,
    required this.onViewHistory,
    required this.onOpenRequest,
  });

  final VoidCallback onNewRequest;
  final VoidCallback onViewHistory;
  final ValueChanged<int> onOpenRequest;

  @override
  Widget build(BuildContext context) {
    final AppUser? user = context.watch<AuthController>().user;
    final SubmissionController submissions = context.watch<SubmissionController>();
    final List<Submission> recent = submissions.submissions.take(3).toList();

    return RefreshIndicator(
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
                      'Hello, ${_firstName(user?.displayName)}',
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: <Widget>[
                        const Icon(Icons.person_outline_rounded,
                            size: 14, color: AppColors.muted),
                        const SizedBox(width: 3),
                        Flexible(
                          child: Text(
                            '@${user?.username ?? ''}',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppColors.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              CircleAvatar(
                radius: 23,
                backgroundColor: AppColors.primary.withValues(alpha: 0.12),
                child: Text(
                  user?.initials ?? '?',
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          _CheckCropCard(onTap: onNewRequest),
          if (submissions.error != null) ...<Widget>[
            const SizedBox(height: 14),
            ErrorBanner(message: submissions.error!),
          ],
          const SizedBox(height: 16),
          Row(
            children: <Widget>[
              _StatCard(
                label: 'Submitted',
                value: '${submissions.total}',
                icon: Icons.assignment_outlined,
                color: AppColors.info,
              ),
              const SizedBox(width: 10),
              _StatCard(
                label: 'Analysing',
                value: '${submissions.awaitingCount}',
                icon: Icons.schedule_rounded,
                color: AppColors.warning,
              ),
              const SizedBox(width: 10),
              _StatCard(
                label: 'Reviewed',
                value: '${submissions.reviewedCount}',
                icon: Icons.verified_rounded,
                color: AppColors.success,
              ),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            children: <Widget>[
              const Expanded(
                child: Text(
                  'Recent submissions',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
              ),
              if (submissions.submissions.isNotEmpty)
                TextButton(
                  onPressed: onViewHistory,
                  child: const Text('View all'),
                ),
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
                  onTap: () => onOpenRequest(submission.id),
                ),
              ),
            ),
          const SizedBox(height: 14),
          const _ExpertHint(),
        ],
      ),
    );
  }

  String _firstName(String? fullName) {
    final String name = (fullName ?? '').trim();
    if (name.isEmpty) return 'Farmer';
    return name.split(RegExp(r'\s+')).first;
  }
}

class _CheckCropCard extends StatelessWidget {
  const _CheckCropCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: <Color>[AppColors.primaryDark, AppColors.primary, AppColors.accent],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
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
                child: const Icon(Icons.camera_alt_rounded,
                    color: Colors.white, size: 24),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Check a sick crop',
                  style: TextStyle(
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
            'Photograph a symptomatic leaf and receive an AI-assisted diagnosis '
            'in seconds. An agronomist then confirms or corrects it.',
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
            label: const Text('Start a review'),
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
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: <Widget>[
            Icon(icon, color: color, size: 20),
            const SizedBox(height: 6),
            Text(
              value,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              label,
              style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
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
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: <Widget>[
          const Icon(Icons.spa_outlined, size: 32, color: AppColors.muted),
          const SizedBox(height: 8),
          const Text(
            'No submissions yet',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 2),
          const Text(
            'Your first crop check will appear here.',
            style: TextStyle(fontSize: 12.5, color: AppColors.muted),
          ),
          const SizedBox(height: 10),
          TextButton(onPressed: onTap, child: const Text('Check a crop now')),
        ],
      ),
    );
  }
}

class _ExpertHint extends StatelessWidget {
  const _ExpertHint();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.info.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.info.withValues(alpha: 0.15)),
      ),
      child: const Row(
        children: <Widget>[
          Icon(Icons.support_agent_rounded, color: AppColors.info, size: 22),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Questions about a case? Open it and tap "Discuss with an agronomist", '
              'or find all your chats under Conversations.',
              style: TextStyle(fontSize: 12.5, color: AppColors.ink, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}
