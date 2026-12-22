import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/error_text.dart';
import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../l10n/app_localizations.dart';
import '../../models/chat_message.dart';
import '../../models/submission.dart';
import '../../services/auth_controller.dart';
import '../../services/submission_controller.dart';
import '../../widgets/authenticated_image.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/error_banner.dart';
import '../../widgets/shell_app_bar.dart';
import '../../widgets/status_chip.dart';
import '../home/home_shell.dart';

/// The farmer's inbox: one conversation per case, with its latest message,
/// most recent activity first. Tapping one opens the chat itself.
class ConversationsScreen extends StatelessWidget {
  const ConversationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    final SubmissionController controller = context.watch<SubmissionController>();
    final List<Submission> conversations = controller.conversations;

    final Widget body;
    if (controller.loading && !controller.loaded) {
      body = const Center(child: CircularProgressIndicator());
    } else if (conversations.isEmpty) {
      body = ScrollableEmptyState(
        child: EmptyState(
          icon: Icons.forum_outlined,
          title: l.conversationsEmptyTitle,
          message: l.conversationsEmptyMessage,
          actionLabel: l.checkCropNow,
          onAction: () => HomeShell.maybeOf(context)?.openNewRequest(),
        ),
      );
    } else {
      body = ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 24),
        itemCount: conversations.length + 1,
        itemBuilder: (BuildContext context, int index) {
          if (index == 0) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Text(
                l.conversationsIntro,
                style: TextStyle(fontSize: 12.5, color: context.palette.muted),
              ),
            );
          }
          final Submission submission = conversations[index - 1];
          return _ConversationTile(
            submission: submission,
            onTap: () => HomeShell.maybeOf(context)?.openChat(submission.id),
          );
        },
      );
    }

    return Scaffold(
      appBar: ShellAppBar(title: Text(l.navConversations)),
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
          Expanded(child: RefreshIndicator(onRefresh: controller.load, child: body)),
        ],
      ),
    );
  }
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({required this.submission, required this.onTap});

  final Submission submission;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    final AppPalette p = context.palette;
    final int? myId = context.watch<AuthController>().user?.id;
    final ChatMessage? last = submission.lastMessage;

    final String preview;
    if (last == null) {
      preview = l.noMessagesYet;
    } else if (last.senderId == myId) {
      preview = l.youPrefix(last.body);
    } else {
      preview = '${last.senderName}: ${last.body}';
    }
    // The agronomist spoke last: the farmer probably has something to read.
    final bool awaitingFarmer = last != null && last.isExpert;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        child: Row(
          children: <Widget>[
            Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                ClipOval(
                  child: SizedBox(
                    width: 52,
                    height: 52,
                    child: AuthenticatedImage(url: submission.imageUrl),
                  ),
                ),
                if (last != null)
                  PositionedDirectional(
                    end: -2,
                    bottom: -2,
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: last.isExpert ? p.brand : p.muted,
                        shape: BoxShape.circle,
                        border: Border.all(color: p.background, width: 2),
                      ),
                      child: Icon(
                        last.isExpert ? Icons.support_agent_rounded : Icons.person_rounded,
                        size: 11,
                        color: Colors.white,
                      ),
                    ),
                  ),
              ],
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
                          '#${submission.id} · ${submission.label ?? submission.cropName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: awaitingFarmer ? FontWeight.w800 : FontWeight.w700,
                            color: p.ink,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        chatStamp(context, submission.lastActivity),
                        style: TextStyle(
                          fontSize: 11.5,
                          color: awaitingFarmer ? p.brand : p.muted,
                          fontWeight: awaitingFarmer ? FontWeight.w700 : FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    preview,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.3,
                      color: awaitingFarmer ? p.ink : p.muted,
                      fontStyle: last == null ? FontStyle.italic : FontStyle.normal,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: <Widget>[
                      StatusChip(status: submission.status),
                      const Spacer(),
                      if (submission.messageCount > 0)
                        Text(
                          l.messageCount(submission.messageCount),
                          style: TextStyle(fontSize: 11, color: p.muted),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
