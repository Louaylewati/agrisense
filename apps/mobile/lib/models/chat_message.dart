import 'diagnosis.dart';

/// A message in a submission's conversation (`/api/submissions/<id>/messages/`).
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.submissionId,
    required this.senderId,
    required this.senderName,
    required this.senderRole,
    required this.body,
    required this.createdAt,
  });

  final int id;
  final int submissionId;
  final int senderId;
  final String senderName;
  final String senderRole;
  final String body;
  final DateTime createdAt;

  /// Written by an agronomist or an admin rather than the farmer.
  bool get isExpert => senderRole != 'farmer';

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ChatMessage(
      id: (json['id'] as num).toInt(),
      submissionId: (json['submission'] as num?)?.toInt() ?? 0,
      senderId: (json['sender'] as num?)?.toInt() ?? 0,
      senderName: json['sender_name'] as String? ?? '',
      senderRole: json['sender_role'] as String? ?? 'farmer',
      body: json['body'] as String? ?? '',
      createdAt: parseDate(json['created_at']),
    );
  }
}
