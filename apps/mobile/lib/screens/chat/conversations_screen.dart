import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/submission.dart';
import '../../services/submission_controller.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/submission_card.dart';
import 'chat_screen.dart';

/// Every case has its own conversation with the agronomists; this lists them.
class ConversationsScreen extends StatelessWidget {
  const ConversationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final SubmissionController controller = context.watch<SubmissionController>();
    final List<Submission> submissions = controller.submissions;

    return RefreshIndicator(
      onRefresh: controller.load,
      child: controller.loading && !controller.loaded
          ? const Center(child: CircularProgressIndicator())
          : submissions.isEmpty
              ? ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: <Widget>[
                    SizedBox(
                      height: MediaQuery.sizeOf(context).height * 0.6,
                      child: const EmptyState(
                        icon: Icons.forum_outlined,
                        title: 'No conversations yet',
                        message: 'Each crop check you submit gets its own conversation '
                            'with the agronomists who review it.',
                      ),
                    ),
                  ],
                )
              : ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                  itemCount: submissions.length + 1,
                  separatorBuilder: (BuildContext context, int index) => const SizedBox(height: 10),
                  itemBuilder: (BuildContext context, int index) {
                    if (index == 0) {
                      return const Text(
                        'Choose a case to talk to the agronomists about it.',
                        style: TextStyle(fontSize: 12.5),
                      );
                    }
                    final Submission submission = submissions[index - 1];
                    return SubmissionCard(
                      submission: submission,
                      trailingIcon: Icons.chat_bubble_outline_rounded,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => ChatScreen(submission: submission)),
                      ),
                    );
                  },
                ),
    );
  }
}
