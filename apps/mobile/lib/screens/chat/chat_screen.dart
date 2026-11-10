import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../models/chat_message.dart';
import '../../models/submission.dart';
import '../../services/api_client.dart';
import '../../services/auth_controller.dart';
import '../../services/submission_controller.dart';
import '../../widgets/status_chip.dart';

/// The conversation between the farmer and the agronomists about one case.
///
/// Messages live on the server, so agronomists answer from the web dashboard
/// and their replies appear here within a few seconds.
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.submission});

  final Submission submission;

  /// How often to ask the server for new messages while the chat is open.
  static const Duration pollInterval = Duration(seconds: 5);

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final List<ChatMessage> _messages = <ChatMessage>[];

  Timer? _poll;
  bool _loaded = false;
  bool _fetching = false;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetch();
    _poll = Timer.periodic(ChatScreen.pollInterval, (_) => _fetch());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Loads the thread the first time, then only messages newer than the last one.
  Future<void> _fetch() async {
    if (_fetching) return;
    _fetching = true;
    try {
      final List<ChatMessage> incoming = await context.read<SubmissionController>().messages(
            widget.submission.id,
            after: _messages.isEmpty ? null : _messages.last.id,
          );
      if (!mounted) return;
      setState(() {
        _loaded = true;
        _error = null;
      });
      _append(incoming);
    } on ApiException catch (error) {
      // Keep what is on screen; the next poll retries.
      if (mounted) setState(() => _error = error.message);
    } finally {
      _fetching = false;
    }
  }

  Future<void> _send([String? preset]) async {
    final String text = (preset ?? _input.text).trim();
    if (text.isEmpty || _sending) return;

    setState(() => _sending = true);
    try {
      final ChatMessage sent =
          await context.read<SubmissionController>().sendMessage(widget.submission.id, text);
      if (!mounted) return;
      _input.clear();
      setState(() => _error = null);
      _append(<ChatMessage>[sent]);
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _append(List<ChatMessage> incoming) {
    final Set<int> known = _messages.map((ChatMessage m) => m.id).toSet();
    final List<ChatMessage> fresh =
        incoming.where((ChatMessage m) => !known.contains(m.id)).toList();
    if (fresh.isEmpty) return;
    setState(() {
      _messages
        ..addAll(fresh)
        ..sort((ChatMessage a, ChatMessage b) => a.id.compareTo(b.id));
    });
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final int? myId = context.watch<AuthController>().user?.id;
    final bool closed = widget.submission.isClosed;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Case conversation'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: AppColors.border),
        ),
      ),
      body: Column(
        children: <Widget>[
          _CaseBanner(submission: widget.submission),
          if (_error != null)
            Container(
              width: double.infinity,
              color: AppColors.danger.withValues(alpha: 0.08),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              child: Text(_error!, style: const TextStyle(fontSize: 11.5, color: AppColors.danger)),
            ),
          Expanded(
            child: !_loaded && _error == null
                ? const Center(child: CircularProgressIndicator())
                : _messages.isEmpty
                    ? _EmptyChat(onSuggestion: closed ? null : _send)
                    : ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
                        itemCount: _messages.length,
                        itemBuilder: (BuildContext context, int index) {
                          final ChatMessage message = _messages[index];
                          return _MessageBubble(message: message, mine: message.senderId == myId);
                        },
                      ),
          ),
          if (closed)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: AppColors.border)),
              ),
              child: const SafeArea(
                top: false,
                child: Text(
                  'This case is closed, so the conversation is read-only.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, color: AppColors.muted),
                ),
              ),
            )
          else
            _Composer(controller: _input, enabled: !_sending, onSend: _send),
        ],
      ),
    );
  }
}

class _CaseBanner extends StatelessWidget {
  const _CaseBanner({required this.submission});

  final Submission submission;

  @override
  Widget build(BuildContext context) {
    final String? label = submission.label;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: <Widget>[
          const Icon(Icons.eco_rounded, color: AppColors.primary, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '#${submission.id} · ${submission.title}${label == null ? '' : ' · $label'}',
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
              ),
            ),
          ),
          const SizedBox(width: 8),
          StatusChip(status: submission.status),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message, required this.mine});

  final ChatMessage message;

  /// Sent by the signed-in user: drawn on the right, in the brand colour.
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final bool expert = !mine;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment:
            expert ? MainAxisAlignment.start : MainAxisAlignment.end,
        children: <Widget>[
          if (expert) ...<Widget>[
            CircleAvatar(
              radius: 16,
              backgroundColor: AppColors.primary.withValues(alpha: 0.12),
              child: Icon(
                message.isExpert ? Icons.support_agent_rounded : Icons.person_outline_rounded,
                size: 17,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Column(
              crossAxisAlignment:
                  expert ? CrossAxisAlignment.start : CrossAxisAlignment.end,
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                  decoration: BoxDecoration(
                    color: expert ? Colors.white : AppColors.primary,
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(14),
                      topRight: const Radius.circular(14),
                      bottomLeft: Radius.circular(expert ? 4 : 14),
                      bottomRight: Radius.circular(expert ? 14 : 4),
                    ),
                    border: expert ? Border.all(color: AppColors.border) : null,
                  ),
                  child: Text(
                    message.body,
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.4,
                      color: expert ? AppColors.ink : Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${mine ? 'You' : message.senderName}'
                  '${message.isExpert && !mine ? ' · Agronomist' : ''}'
                  ' · ${formatTime(message.createdAt)}',
                  style: const TextStyle(fontSize: 10, color: AppColors.muted),
                ),
              ],
            ),
          ),
          if (!expert) ...<Widget>[
            const SizedBox(width: 8),
            CircleAvatar(
              radius: 16,
              backgroundColor: AppColors.primary.withValues(alpha: 0.12),
              child: Text(
                (context.read<AuthController>().user?.initials ?? 'F'),
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _EmptyChat extends StatelessWidget {
  const _EmptyChat({required this.onSuggestion});

  /// Null when the case is closed and nothing can be sent.
  final ValueChanged<String>? onSuggestion;

  @override
  Widget build(BuildContext context) {
    const List<String> suggestions = <String>[
      'Is the diagnosis certain?',
      'How should I treat this?',
      'Should I remove the affected leaves?',
    ];

    return ListView(
      padding: const EdgeInsets.all(24),
      children: <Widget>[
        const SizedBox(height: 20),
        Center(
          child: Container(
            width: 66,
            height: 66,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.support_agent_rounded, size: 32, color: AppColors.primary),
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Ask an agronomist',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.ink),
        ),
        const SizedBox(height: 6),
        const Text(
          'The agronomists reviewing this case see your messages on their '
          'dashboard and reply here, usually within a working day.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.45),
        ),
        if (onSuggestion != null) ...<Widget>[
          const SizedBox(height: 22),
          ...suggestions.map(
            (String text) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OutlinedButton(
                onPressed: () => onSuggestion!(text),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(44),
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                child: Row(
                  children: <Widget>[
                    const Icon(Icons.chat_bubble_outline_rounded, size: 16),
                    const SizedBox(width: 8),
                    Expanded(child: Text(text, style: const TextStyle(fontSize: 12.5))),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.enabled,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool enabled;
  final ValueChanged<String?> onSend;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Expanded(
              child: TextField(
                controller: controller,
                enabled: enabled,
                minLines: 1,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                maxLength: 2000,
                textInputAction: TextInputAction.send,
                onSubmitted: enabled ? onSend : null,
                decoration: InputDecoration(
                  hintText: enabled ? 'Write a message…' : 'Sending…',
                  isDense: true,
                  counterText: '',
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Tooltip(
              message: 'Send message',
              child: SizedBox(
                width: 46,
                height: 46,
                child: FilledButton(
                  onPressed: enabled ? () => onSend(null) : null,
                  style: FilledButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(46, 46),
                    shape: const CircleBorder(),
                  ),
                  child: const Icon(Icons.send_rounded, size: 20),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
