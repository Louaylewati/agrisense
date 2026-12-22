import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_config.dart';
import '../../core/error_text.dart';
import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../core/validators.dart';
import '../../l10n/app_localizations.dart';
import '../../models/chat_message.dart';
import '../../models/submission.dart';
import '../../services/api_client.dart';
import '../../services/auth_controller.dart';
import '../../services/notification_service.dart';
import '../../services/submission_controller.dart';
import '../../widgets/error_banner.dart';
import '../../widgets/status_chip.dart';

/// The conversation between the farmer and the agronomists about one case.
///
/// Messages live on the server, so agronomists answer from the web dashboard.
/// Their replies appear here at once when a push notification announces them,
/// and within a few seconds otherwise (the screen polls while it is visible).
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.submissionId});

  final int submissionId;

  /// How often to ask the server for new messages while the chat is open.
  static const Duration pollInterval = Duration(seconds: 5);

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with WidgetsBindingObserver {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _input = TextEditingController();
  final FocusNode _inputFocus = FocusNode();
  final ScrollController _scroll = ScrollController();
  final List<ChatMessage> _messages = <ChatMessage>[];

  /// Messages already on screen when the thread first loaded: they do not fade in.
  final Set<int> _initialIds = <int>{};

  Timer? _poll;
  StreamSubscription<NotificationTarget>? _pushes;
  bool _loaded = false;
  bool _fetching = false;
  bool _sending = false;
  Object? _loadError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pushes = context.read<NotificationService>().updates.listen((NotificationTarget target) {
      if (target.submissionId == widget.submissionId) _fetch();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ensureSubmission();
      _fetch();
    });
    _startPolling();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _pushes?.cancel();
    _input.dispose();
    _inputFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // No polling while the phone is locked or the app is in the background.
    if (state == AppLifecycleState.resumed) {
      _fetch();
      _startPolling();
    } else if (state == AppLifecycleState.paused) {
      _poll?.cancel();
    }
  }

  void _startPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(ChatScreen.pollInterval, (_) => _fetch());
  }

  /// Opened from a notification before the list loaded: fetch the case itself.
  Future<void> _ensureSubmission() async {
    final SubmissionController controller = context.read<SubmissionController>();
    if (controller.findById(widget.submissionId) != null) return;
    try {
      await controller.refresh(widget.submissionId);
    } on ApiException {
      // The thread request below reports the problem.
    }
  }

  /// Loads the thread the first time, then only messages newer than the last one.
  Future<void> _fetch() async {
    if (_fetching || !mounted) return;
    _fetching = true;
    try {
      final List<ChatMessage> incoming = await context.read<SubmissionController>().messages(
            widget.submissionId,
            after: _messages.isEmpty ? null : _messages.last.id,
          );
      if (!mounted) return;
      if (!_loaded) _initialIds.addAll(incoming.map((ChatMessage m) => m.id));
      setState(() {
        _loaded = true;
        _loadError = null;
      });
      _append(incoming);
    } on ApiException catch (error) {
      // Keep what is on screen; the next poll retries.
      if (mounted) setState(() => _loadError = error);
    } finally {
      _fetching = false;
    }
  }

  Future<void> _send([String? preset]) async {
    if (_sending) return;
    if (preset != null) _input.text = preset;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final String text = _input.text.trim();

    setState(() => _sending = true);
    try {
      final ChatMessage sent =
          await context.read<SubmissionController>().sendMessage(widget.submissionId, text);
      if (!mounted) return;
      _input.clear();
      _formKey.currentState?.reset();
      _append(<ChatMessage>[sent]);
    } on ApiException catch (error) {
      if (mounted) {
        final AppLocalizations l = AppLocalizations.of(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(apiErrorText(l, error)),
            action: SnackBarAction(label: l.retry, onPressed: _send),
          ),
        );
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
    final AppLocalizations l = AppLocalizations.of(context);
    final AppPalette p = context.palette;
    final int? myId = context.watch<AuthController>().user?.id;
    // Watched, so the banner follows status changes (e.g. the case gets closed).
    final Submission? submission =
        context.watch<SubmissionController>().findById(widget.submissionId);
    final bool closed = submission?.isClosed ?? false;

    final Widget thread;
    if (!_loaded && _loadError == null) {
      thread = const Center(child: CircularProgressIndicator());
    } else if (!_loaded) {
      thread = _LoadFailed(message: apiErrorText(l, _loadError!), onRetry: _fetch);
    } else if (_messages.isEmpty) {
      thread = _EmptyChat(onSuggestion: closed ? null : (String text) => _send(text));
    } else {
      thread = ListView.builder(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
        itemCount: _messages.length,
        itemBuilder: (BuildContext context, int index) {
          final ChatMessage message = _messages[index];
          return _MessageBubble(
            key: ValueKey<int>(message.id),
            message: message,
            mine: message.senderId == myId,
            animate: !_initialIds.contains(message.id),
          );
        },
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(l.chatTitle),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: p.border),
        ),
      ),
      body: Column(
        children: <Widget>[
          if (submission != null) _CaseBanner(submission: submission),
          if (_loaded && _loadError != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: ErrorBanner(message: apiErrorText(l, _loadError!), onRetry: _fetch),
            ),
          Expanded(child: thread),
          if (closed)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: p.surface,
                border: Border(top: BorderSide(color: p.border)),
              ),
              child: SafeArea(
                top: false,
                child: Text(
                  l.chatClosed,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, color: p.muted),
                ),
              ),
            )
          else
            _Composer(
              formKey: _formKey,
              controller: _input,
              focusNode: _inputFocus,
              sending: _sending,
              onSend: () => _send(),
            ),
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
    final AppPalette p = context.palette;
    final String? label = submission.label;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(bottom: BorderSide(color: p.border)),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.eco_rounded, color: p.brand, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '#${submission.id} · ${submission.title}${label == null ? '' : ' · $label'}',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: p.ink),
            ),
          ),
          const SizedBox(width: 8),
          StatusChip(status: submission.status),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatefulWidget {
  const _MessageBubble({
    super.key,
    required this.message,
    required this.mine,
    required this.animate,
  });

  final ChatMessage message;

  /// Sent by the signed-in user: drawn at the end side, in the brand colour.
  final bool mine;

  /// A new message: fades in instead of appearing abruptly.
  final bool animate;

  @override
  State<_MessageBubble> createState() => _MessageBubbleState();
}

class _MessageBubbleState extends State<_MessageBubble> {
  late bool _visible = !widget.animate;

  @override
  void initState() {
    super.initState();
    if (!_visible) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _visible = true);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    final AppPalette p = context.palette;
    final ChatMessage message = widget.message;
    final bool mine = widget.mine;
    const Radius round = Radius.circular(14);
    const Radius tail = Radius.circular(4);

    final Widget avatar = CircleAvatar(
      radius: 16,
      backgroundColor: p.brand.withValues(alpha: 0.14),
      child: mine
          ? Text(
              context.read<AuthController>().user?.initials ?? '?',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: p.brand),
            )
          : Icon(
              message.isExpert ? Icons.support_agent_rounded : Icons.person_outline_rounded,
              size: 17,
              color: p.brand,
            ),
    );

    return AnimatedOpacity(
      opacity: _visible ? 1 : 0,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOut,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start,
          children: <Widget>[
            if (!mine) ...<Widget>[avatar, const SizedBox(width: 8)],
            Flexible(
              child: Column(
                crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                    decoration: BoxDecoration(
                      color: mine ? AppColors.primary : p.surface,
                      // Directional, so the tail sits on the correct side in Arabic too.
                      borderRadius: BorderRadiusDirectional.only(
                        topStart: round,
                        topEnd: round,
                        bottomStart: mine ? round : tail,
                        bottomEnd: mine ? tail : round,
                      ),
                      border: mine ? null : Border.all(color: p.border),
                    ),
                    child: Text(
                      message.body,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.4,
                        color: mine ? Colors.white : p.ink,
                      ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${mine ? l.you : message.senderName}'
                    '${message.isExpert && !mine ? ' · ${l.agronomist}' : ''}'
                    ' · ${formatTime(context, message.createdAt)}',
                    style: TextStyle(fontSize: 10.5, color: p.muted),
                  ),
                ],
              ),
            ),
            if (mine) ...<Widget>[const SizedBox(width: 8), avatar],
          ],
        ),
      ),
    );
  }
}

class _LoadFailed extends StatelessWidget {
  const _LoadFailed({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    final AppPalette p = context.palette;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.cloud_off_rounded, size: 40, color: p.muted),
            const SizedBox(height: 12),
            Text(
              l.chatLoadFailed,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: p.ink),
            ),
            const SizedBox(height: 6),
            Text(message, textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: onRetry,
              style: OutlinedButton.styleFrom(minimumSize: const Size(160, 44)),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(l.retry),
            ),
          ],
        ),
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
    final AppLocalizations l = AppLocalizations.of(context);
    final AppPalette p = context.palette;
    final List<String> suggestions = <String>[
      l.chatSuggestion1,
      l.chatSuggestion2,
      l.chatSuggestion3,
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
              color: p.brand.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.support_agent_rounded, size: 32, color: p.brand),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          l.chatEmptyTitle,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: p.ink),
        ),
        const SizedBox(height: 6),
        Text(
          l.chatEmptyBody,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12.5, color: p.muted, height: 1.45),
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
                  alignment: AlignmentDirectional.centerStart,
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
    required this.formKey,
    required this.controller,
    required this.focusNode,
    required this.sending,
    required this.onSend,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool sending;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    final AppPalette p = context.palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(top: BorderSide(color: p.border)),
      ),
      child: SafeArea(
        top: false,
        child: Form(
          key: formKey,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                // Stays enabled while sending, so the keyboard does not close after each message.
                child: TextFormField(
                  controller: controller,
                  focusNode: focusNode,
                  minLines: 1,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.send,
                  onFieldSubmitted: (_) => onSend(),
                  validator: Validators(l).message(AppConfig.maxMessageLength),
                  decoration: InputDecoration(
                    hintText: l.chatHint,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Tooltip(
                message: l.sendMessage,
                child: SizedBox(
                  width: 46,
                  height: 46,
                  child: FilledButton(
                    onPressed: sending ? null : onSend,
                    style: FilledButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(46, 46),
                      shape: const CircleBorder(),
                    ),
                    child: sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        // Mirrors itself in right-to-left languages.
                        : const Icon(Icons.send_rounded, size: 20),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
