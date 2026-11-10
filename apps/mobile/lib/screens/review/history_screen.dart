import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../models/submission.dart';
import '../../services/submission_controller.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/error_banner.dart';
import '../../widgets/submission_card.dart';
import 'request_detail_screen.dart';
import 'request_review_screen.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  String? _filter; // null = all

  static const List<String> _statuses = <String>[
    SubmissionStatus.submitted,
    SubmissionStatus.diagnosed,
    SubmissionStatus.reviewed,
    SubmissionStatus.closed,
  ];

  @override
  Widget build(BuildContext context) {
    final SubmissionController controller = context.watch<SubmissionController>();
    final List<Submission> visible = _filter == null
        ? controller.submissions
        : controller.submissions.where((Submission s) => s.status == _filter).toList();

    return RefreshIndicator(
      onRefresh: controller.load,
      child: Column(
        children: <Widget>[
          SizedBox(
            height: 54,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: <Widget>[
                  _chip(null, 'All (${controller.total})'),
                  for (final String status in _statuses) _chip(status, statusLabel(status)),
                ],
              ),
            ),
          ),
          const Divider(height: 1),
          if (controller.error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: ErrorBanner(message: controller.error!),
            ),
          Expanded(
            child: controller.loading && !controller.loaded
                ? const Center(child: CircularProgressIndicator())
                : visible.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: <Widget>[
                          SizedBox(
                            height: MediaQuery.sizeOf(context).height * 0.55,
                            child: EmptyState(
                              icon: Icons.assignment_outlined,
                              title: _filter == null ? 'No submissions yet' : 'Nothing in this filter',
                              message: _filter == null
                                  ? 'Submit a leaf photo to get an AI-assisted '
                                      'diagnosis and expert advice.'
                                  : 'Try another status to see your other submissions.',
                              actionLabel: _filter == null ? 'Check a crop' : null,
                              onAction: _filter == null
                                  ? () => Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) => const RequestReviewScreen(),
                                        ),
                                      )
                                  : null,
                            ),
                          ),
                        ],
                      )
                    : ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                        itemCount: visible.length,
                        separatorBuilder: (BuildContext context, int index) =>
                            const SizedBox(height: 10),
                        itemBuilder: (BuildContext context, int index) {
                          final Submission submission = visible[index];
                          return SubmissionCard(
                            submission: submission,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => RequestDetailScreen(submissionId: submission.id),
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String? status, String label) {
    final bool selected = _filter == status;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        labelStyle: TextStyle(
          fontSize: 12.5,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? Colors.white : AppColors.ink,
        ),
        selectedColor: AppColors.primary,
        backgroundColor: Colors.white,
        side: BorderSide(color: selected ? AppColors.primary : AppColors.border),
        onSelected: (_) => setState(() => _filter = status),
      ),
    );
  }
}
