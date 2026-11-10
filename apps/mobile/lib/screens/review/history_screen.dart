import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../models/review_request.dart';
import '../../services/review_controller.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/request_card.dart';
import 'request_detail_screen.dart';
import 'request_review_screen.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  String? _filter; // null = all

  @override
  Widget build(BuildContext context) {
    final ReviewController reviews = context.watch<ReviewController>();
    final List<ReviewRequest> visible = _filter == null
        ? reviews.requests
        : reviews.requests.where((ReviewRequest r) => r.status == _filter).toList();

    return RefreshIndicator(
      onRefresh: () async {
        await reviews.load();
        await reviews.syncPendingDiagnoses(force: true);
      },
      child: Column(
        children: <Widget>[
          SizedBox(
            height: 54,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              children: <Widget>[
                _chip(null, 'All (${reviews.total})'),
                _chip(RequestStatus.pending, 'Pending'),
                _chip(RequestStatus.diagnosed, 'Diagnosed'),
                _chip(RequestStatus.reviewed, 'Reviewed'),
                _chip(RequestStatus.rejected, 'Rejected'),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: reviews.loading && reviews.requests.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : visible.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: <Widget>[
                          SizedBox(
                            height: MediaQuery.sizeOf(context).height * 0.55,
                            child: EmptyState(
                              icon: Icons.assignment_outlined,
                              title: _filter == null
                                  ? 'No requests yet'
                                  : 'Nothing in this filter',
                              message: _filter == null
                                  ? 'Submit a leaf photo to get an AI-assisted '
                                      'diagnosis and expert advice.'
                                  : 'Try another status to see your other requests.',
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
                          final ReviewRequest request = visible[index];
                          return RequestCard(
                            request: request,
                            onTap: () async {
                              await Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => RequestDetailScreen(
                                    requestId: request.id,
                                  ),
                                ),
                              );
                              if (context.mounted) reviews.load();
                            },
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
