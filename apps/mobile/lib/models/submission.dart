import 'chat_message.dart';
import 'diagnosis.dart';

/// Where a submission is in the backend workflow. It only moves forward.
class SubmissionStatus {
  const SubmissionStatus._();

  static const String submitted = 'submitted';
  static const String diagnosed = 'diagnosed';
  static const String reviewed = 'reviewed';
  static const String closed = 'closed';
}

/// A leaf photo a farmer sent for diagnosis (`/api/submissions/`).
class Submission {
  const Submission({
    required this.id,
    required this.cropName,
    required this.status,
    required this.submittedAt,
    required this.updatedAt,
    this.regionName,
    this.description = '',
    this.imageUrl,
    this.predictionError = '',
    this.diagnosis,
    this.verifiedLabel,
    this.closedAt,
    this.messageCount = 0,
    this.lastMessage,
  });

  final int id;
  final String cropName;
  final String? regionName;
  final String description;
  final String status;

  /// Permission-checked photo URL; fetch it with the signed-in [ApiClient].
  final String? imageUrl;

  /// Why the model could not diagnose the photo yet (empty while it is working).
  final String predictionError;
  final Diagnosis? diagnosis;

  /// The agronomist-verified disease, once the case is reviewed.
  final String? verifiedLabel;
  final DateTime submittedAt;
  final DateTime updatedAt;
  final DateTime? closedAt;

  /// Size of the case's conversation, and its newest message (for the chat list).
  final int messageCount;
  final ChatMessage? lastMessage;

  /// When the case last saw activity: its newest message, else its submission.
  DateTime get lastActivity => lastMessage?.createdAt ?? submittedAt;

  /// This case after new messages appeared in its conversation.
  Submission withNewMessages(int added, ChatMessage newest) => Submission(
        id: id,
        cropName: cropName,
        status: status,
        submittedAt: submittedAt,
        updatedAt: updatedAt,
        regionName: regionName,
        description: description,
        imageUrl: imageUrl,
        predictionError: predictionError,
        diagnosis: diagnosis,
        verifiedLabel: verifiedLabel,
        closedAt: closedAt,
        messageCount: messageCount + added,
        lastMessage: newest,
      );

  /// The server's worker is still running the model on this photo.
  bool get awaitingModel => status == SubmissionStatus.submitted && predictionError.isEmpty;

  /// The model failed so far; the worker retries, and agronomists can re-run it.
  bool get modelFailed => status == SubmissionStatus.submitted && predictionError.isNotEmpty;

  bool get isClosed => status == SubmissionStatus.closed;

  /// The label to show the farmer: verified if reviewed, else the model's.
  String? get label => verifiedLabel ?? diagnosis?.predictedClass;

  String get title => regionName == null ? cropName : '$cropName · $regionName';

  /// Hero tag shared by the photo in lists and on the detail screen.
  String get heroTag => 'submission-photo-$id';

  factory Submission.fromJson(Map<String, dynamic> json) {
    final Object? diagnosis = json['diagnosis'];
    final Object? closedAt = json['closed_at'];
    final Object? lastMessage = json['last_message'];
    return Submission(
      id: (json['id'] as num).toInt(),
      cropName: json['crop_name'] as String? ?? '',
      regionName: json['region_name'] as String?,
      description: json['description'] as String? ?? '',
      status: json['status'] as String? ?? SubmissionStatus.submitted,
      imageUrl: json['image'] as String?,
      predictionError: json['prediction_error'] as String? ?? '',
      diagnosis: diagnosis is Map ? Diagnosis.fromJson(Map<String, dynamic>.from(diagnosis)) : null,
      verifiedLabel: json['verified_label'] as String?,
      submittedAt: parseDate(json['submitted_at']),
      updatedAt: parseDate(json['updated_at']),
      closedAt: closedAt == null ? null : parseDate(closedAt),
      messageCount: (json['message_count'] as num?)?.toInt() ?? 0,
      lastMessage: lastMessage is Map
          ? ChatMessage.fromJson(<String, dynamic>{
              ...Map<String, dynamic>.from(lastMessage),
              'submission': json['id'],
            })
          : null,
    );
  }
}
