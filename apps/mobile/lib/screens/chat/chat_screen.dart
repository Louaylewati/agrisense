import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_config.dart';
import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../models/chat_message.dart';
import '../../models/review_request.dart';
import '../../services/auth_controller.dart';
import '../../services/review_controller.dart';
import '../../widgets/status_chip.dart';

/// Conversation with an agronomist.
///
/// With no [caseRequest] this is the general expert thread (embedded in the
/// home shell). With a request it becomes a case-specific chat opened from the
/// request detail screen, and provides its own app bar.
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, this.caseRequest});

  final ReviewRequest? caseRequest;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final List<ChatMessage> _messages = <ChatMessage>[];

  bool _expertTyping = false;
  late final String _threadId;

  bool get _demoMode => AppConfig.demoExpertReplies && !AppConfig.usesBackend;

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthController>().user;
    _threadId =
        widget.caseRequest?.id ?? ReviewController.generalThreadIdFor(user?.id);
    _reload();
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _reload() {
    final List<ChatMessage> loaded =
        context.read<ReviewController>().messagesFor(_threadId);
    setState(() {
      _messages
        ..clear()
        ..addAll(loaded);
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

  Future<void> _send([String? preset]) async {
    final String text = (preset ?? _input.text).trim();
    if (text.isEmpty || _expertTyping) return;

    final ReviewController reviews = context.read<ReviewController>();
    _input.clear();
    await reviews.addMessage(_threadId, text: text, isExpert: false);
    if (!mounted) return;
    _reload();

    if (_demoMode) {
      setState(() => _expertTyping = true);
      _scrollToBottom();
      await Future<void>.delayed(const Duration(milliseconds: 1400));
      if (!mounted) return;
      await reviews.addMessage(
        _threadId,
        text: _demoReply(text),
        isExpert: true,
      );
      if (!mounted) return;
      setState(() => _expertTyping = false);
      _reload();
    }
  }

  String _demoReply(String text) {
    final String lower = text.toLowerCase();
    if (lower.contains('rust')) {
      return 'Leaf rust spreads quickly in humid weather. Remove and destroy '
          'heavily infected leaves, avoid overhead irrigation, and apply a '
          'registered fungicide following the label dose. Send a clear photo '
          'here and I will confirm the diagnosis.';
    }
    if (lower.contains('powdery') || lower.contains('white') || lower.contains('mildew')) {
      return 'That sounds like powdery mildew. Improve air circulation, water at '
          'the base of the plant, and apply a sulphur- or potassium-bicarbonate '
          'based product. Avoid excess nitrogen, which favours the disease.';
    }
    if (lower.contains('yellow') || lower.contains('yellowing')) {
      return 'Yellowing can come from nutrient deficiency, water stress or an '
          'early disease. Check whether the older or newer leaves are affected '
          'first. A photo of the whole plant plus one close-up of the leaf would '
          'help me narrow it down.';
    }
    if (lower.contains('photo') || lower.contains('image') || lower.contains('picture')) {
      return 'Open "New sickness review" from the menu, take a close-up of the '
          'affected leaf in good light, select the crop and region, then submit. '
          'The AI result and your case will appear in Request history.';
    }
    if (lower.contains('water') || lower.contains('irrigat')) {
      return 'For most leaf diseases, keep the foliage dry: water early in the '
          'morning at the base, space plants for airflow, and remove fallen '
          'infected leaves. Which crop are you growing?';
    }
    return 'Thanks for the details. Could you tell me the crop, the region, and '
        'how long the symptoms have been present? If you can attach a close-up '
        'photo of the affected leaf, I can give more specific advice.';
  }

  @override
  Widget build(BuildContext context) {
    final Widget body = _buildBody(context);
    if (widget.caseRequest == null) return body;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Case chat'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: AppColors.border),
        ),
      ),
      body: body,
    );
  }

  Widget _buildBody(BuildContext context) {
    final ReviewRequest? request = widget.caseRequest;

    return Column(
      children: <Widget>[
        if (request != null) _CaseBanner(request: request),
        if (_demoMode)
          Container(
            width: double.infinity,
            color: AppColors.warning.withValues(alpha: 0.1),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            child: const Row(
              children: <Widget>[
                Icon(Icons.science_outlined, size: 14, color: AppColors.warning),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Demo mode — expert replies are simulated on this device.',
                    style: TextStyle(fontSize: 11, color: AppColors.ink),
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: _messages.isEmpty && !_expertTyping
              ? _EmptyChat(onSuggestion: _send)
              : ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
                  itemCount: _messages.length + (_expertTyping ? 1 : 0),
                  itemBuilder: (BuildContext context, int index) {
                    if (index == _messages.length) {
                      return const _TypingBubble();
                    }
                    return _MessageBubble(message: _messages[index]);
                  },
                ),
        ),
        _Composer(
          controller: _input,
          enabled: !_expertTyping,
          onSend: _send,
        ),
      ],
    );
  }
}

class _CaseBanner extends StatelessWidget {
  const _CaseBanner({required this.request});

  final ReviewRequest request;

  @override
  Widget build(BuildContext context) {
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
              '${request.crop} · ${request.region}'
              '${request.hasDiagnosis ? ' · ${request.diagnosis!.predictedClass}' : ''}',
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
              ),
            ),
          ),
          const SizedBox(width: 8),
          StatusChip(status: request.status),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final bool expert = message.isExpert;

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
              child: const Icon(Icons.support_agent_rounded,
                  size: 17, color: AppColors.primary),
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
                    message.text,
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.4,
                      color: expert ? AppColors.ink : Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${expert ? 'Expert' : 'You'} · ${formatTime(message.createdAt)}',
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

class _TypingBubble extends StatelessWidget {
  const _TypingBubble();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: <Widget>[
          CircleAvatar(
            radius: 16,
            backgroundColor: AppColors.primary.withValues(alpha: 0.12),
            child: const Icon(Icons.support_agent_rounded,
                size: 17, color: AppColors.primary),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: const SizedBox(
              width: 30,
              height: 10,
              child: LinearProgressIndicator(minHeight: 3),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyChat extends StatelessWidget {
  const _EmptyChat({required this.onSuggestion});

  final ValueChanged<String> onSuggestion;

  @override
  Widget build(BuildContext context) {
    const List<String> suggestions = <String>[
      'How do I treat leaf rust?',
      'My tomato leaves are turning yellow',
      'How do I send a leaf photo?',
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
            child: const Icon(Icons.support_agent_rounded,
                size: 32, color: AppColors.primary),
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Talk to an agronomist',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Describe the problem, or open a request from history to discuss a '
          'specific case. Photos and symptoms help the expert answer faster.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.45),
        ),
        const SizedBox(height: 22),
        ...suggestions.map(
          (String text) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OutlinedButton(
              onPressed: () => onSuggestion(text),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(44),
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              child: Row(
                children: <Widget>[
                  const Icon(Icons.chat_bubble_outline_rounded, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      text,
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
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
                textInputAction: TextInputAction.send,
                onSubmitted: enabled ? onSend : null,
                decoration: InputDecoration(
                  hintText: enabled ? 'Write a message…' : 'Expert is replying…',
                  isDense: true,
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
