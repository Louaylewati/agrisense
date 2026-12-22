import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/error_text.dart';
import '../../core/formatters.dart';
import '../../core/routes.dart';
import '../../l10n/app_localizations.dart';
import '../../models/submission.dart';
import '../../services/submission_controller.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/error_banner.dart';
import '../../widgets/shell_app_bar.dart';
import '../../widgets/submission_card.dart';
import '../home/home_shell.dart';

/// Every submission, with one tab per status.
class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  /// Null is the "All" tab.
  static const List<String?> _filters = <String?>[
    null,
    SubmissionStatus.submitted,
    SubmissionStatus.diagnosed,
    SubmissionStatus.reviewed,
    SubmissionStatus.closed,
  ];

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    final SubmissionController controller = context.watch<SubmissionController>();

    int countFor(String? status) => status == null
        ? controller.total
        : controller.submissions.where((Submission s) => s.status == status).length;

    return DefaultTabController(
      length: _filters.length,
      child: Scaffold(
        appBar: ShellAppBar(
          title: Text(l.navRequestHistory),
          bottom: TabBar(
            isScrollable: true,
            tabs: <Widget>[
              for (final String? status in _filters)
                Tab(
                  text: '${status == null ? l.historyAll : statusLabel(l, status)}'
                      ' (${countFor(status)})',
                ),
            ],
          ),
        ),
        body: Column(
          children: <Widget>[
            if (controller.failure != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: ErrorBanner(
                  message: apiErrorText(l, controller.failure!),
                  onRetry: controller.load,
                ),
              ),
            Expanded(
              child: TabBarView(
                children: <Widget>[
                  for (final String? status in _filters) _StatusList(status: status),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusList extends StatelessWidget {
  const _StatusList({required this.status});

  final String? status;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    final SubmissionController controller = context.watch<SubmissionController>();
    final List<Submission> visible = status == null
        ? controller.submissions
        : controller.submissions.where((Submission s) => s.status == status).toList();

    if (controller.loading && !controller.loaded) {
      return const Center(child: CircularProgressIndicator());
    }

    return RefreshIndicator(
      onRefresh: controller.load,
      child: visible.isEmpty
          ? ScrollableEmptyState(
              child: EmptyState(
                icon: Icons.assignment_outlined,
                title: status == null ? l.noSubmissionsTitle : l.historyFilterEmptyTitle,
                message: status == null ? l.historyEmptyMessage : l.historyFilterEmptyMessage,
                actionLabel: status == null ? l.checkCropNow : null,
                onAction: status == null ? () => HomeShell.maybeOf(context)?.openNewRequest() : null,
              ),
            )
          : ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
              itemCount: visible.length,
              itemBuilder: (BuildContext context, int index) {
                final Submission submission = visible[index];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: SubmissionCard(
                    submission: submission,
                    onTap: () => Navigator.of(context).pushNamed(
                      Routes.requestDetail,
                      arguments: RequestDetailArgs(submission.id),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
