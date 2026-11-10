/// A single message in an expert conversation thread.
///
/// A thread is identified by [threadId]: either `general` for the always-available
/// expert chat, or the id of a review request for a case-specific discussion.
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.threadId,
    required this.senderId,
    required this.senderName,
    required this.isExpert,
    required this.text,
    required this.createdAt,
  });

  final String id;
  final String threadId;
  final String senderId;
  final String senderName;
  final bool isExpert;
  final String text;
  final DateTime createdAt;

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ChatMessage(
      id: json['id'] as String? ?? '',
      threadId: json['threadId'] as String? ?? 'general',
      senderId: json['senderId'] as String? ?? '',
      senderName: json['senderName'] as String? ?? 'Farmer',
      isExpert: json['isExpert'] as bool? ?? false,
      text: json['text'] as String? ?? '',
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'threadId': threadId,
        'senderId': senderId,
        'senderName': senderName,
        'isExpert': isExpert,
        'text': text,
        'createdAt': createdAt.toIso8601String(),
      };
}
