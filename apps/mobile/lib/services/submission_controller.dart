import 'package:flutter/foundation.dart';

import '../models/chat_message.dart';
import '../models/reference.dart';
import '../models/submission.dart';
import 'api_client.dart';

/// The signed-in farmer's submissions, the reference lists, and case chats.
///
/// The backend is the source of truth: it stores the photo, runs the model in
/// its worker and keeps every agronomist review. The farmer only sees their own
/// submissions (business rule 1), so no filtering happens here.
class SubmissionController extends ChangeNotifier {
  SubmissionController(this._api);

  final ApiClient _api;

  /// Safety cap on pages fetched per refresh (20 submissions each).
  static const int _maxPages = 10;

  List<Submission> _submissions = <Submission>[];
  List<Crop> _crops = <Crop>[];
  List<Region> _regions = <Region>[];
  bool _loading = false;
  bool _loaded = false;
  bool _submitting = false;
  ApiException? _failure;

  List<Submission> get submissions => List<Submission>.unmodifiable(_submissions);
  List<Crop> get crops => List<Crop>.unmodifiable(_crops);
  List<Region> get regions => List<Region>.unmodifiable(_regions);
  bool get loading => _loading;
  bool get loaded => _loaded;
  bool get submitting => _submitting;

  /// Why the last [load] failed, if it did.
  ApiException? get failure => _failure;
  String? get error => _failure?.message;

  /// Every case, by latest activity: the newest message, else the submission date.
  List<Submission> get conversations => List<Submission>.of(_submissions)
    ..sort((Submission a, Submission b) => b.lastActivity.compareTo(a.lastActivity));

  int get total => _submissions.length;
  int get awaitingCount =>
      _submissions.where((Submission s) => s.status == SubmissionStatus.submitted).length;
  int get diagnosedCount =>
      _submissions.where((Submission s) => s.status == SubmissionStatus.diagnosed).length;
  int get reviewedCount => _submissions
      .where((Submission s) =>
          s.status == SubmissionStatus.reviewed || s.status == SubmissionStatus.closed)
      .length;

  Submission? findById(int id) {
    for (final Submission submission in _submissions) {
      if (submission.id == id) return submission;
    }
    return null;
  }

  /// Drops everything when the account changes, so nothing leaks between users.
  void clear() {
    _submissions = <Submission>[];
    _loaded = false;
    _failure = null;
    notifyListeners();
  }

  /// Reloads the list, newest first.
  Future<void> load() async {
    if (_loading) return;
    _loading = true;
    _failure = null;
    notifyListeners();
    try {
      final List<Submission> all = <Submission>[];
      String? next = '/api/submissions/';
      for (int page = 0; next != null && page < _maxPages; page++) {
        final Map<String, dynamic> data = await _api.get(next) as Map<String, dynamic>;
        all.addAll(_list(data['results']).map(Submission.fromJson));
        next = data['next'] as String?;
      }
      _submissions = all;
      _loaded = true;
    } on ApiException catch (error) {
      _failure = error;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// Loads the crops and regions for the request form, once.
  Future<void> loadReferenceData() async {
    if (_crops.isNotEmpty) return;
    final List<dynamic> results = await Future.wait(<Future<dynamic>>[
      _api.get('/api/crops/'),
      _api.get('/api/regions/'),
    ]);
    _crops = _list(results[0]).map(Crop.fromJson).toList();
    _regions = _list(results[1]).map(Region.fromJson).toList();
    notifyListeners();
  }

  /// Uploads a leaf photo. The server answers straight away; its worker then
  /// runs the model, so poll [refresh] until [Submission.awaitingModel] is false.
  Future<Submission> create({
    required int cropId,
    int? regionId,
    required String description,
    required Uint8List imageBytes,
    required String filename,
  }) async {
    _submitting = true;
    notifyListeners();
    try {
      final Map<String, dynamic> data = await _api.postMultipart(
        '/api/submissions/',
        fields: <String, String>{
          'crop': '$cropId',
          if (regionId != null) 'region': '$regionId',
          if (description.trim().isNotEmpty) 'description': description.trim(),
        },
        file: UploadFile(field: 'image', bytes: imageBytes, filename: filename),
      ) as Map<String, dynamic>;
      final Submission created = Submission.fromJson(data);
      _submissions = <Submission>[created, ..._submissions.where((Submission s) => s.id != created.id)];
      return created;
    } finally {
      _submitting = false;
      notifyListeners();
    }
  }

  /// Re-reads one submission, e.g. while the model is running or after a review.
  Future<Submission> refresh(int id) async {
    final Submission latest =
        Submission.fromJson(await _api.get('/api/submissions/$id/') as Map<String, dynamic>);
    final int index = _submissions.indexWhere((Submission s) => s.id == id);
    _submissions = <Submission>[..._submissions];
    if (index >= 0) {
      _submissions[index] = latest;
    } else {
      _submissions.insert(0, latest);
    }
    notifyListeners();
    return latest;
  }

  /// A submission's conversation, oldest first; with [after], only newer messages.
  Future<List<ChatMessage>> messages(int submissionId, {int? after}) async {
    final Object? data = await _api.get(
      '/api/submissions/$submissionId/messages/',
      query: after == null ? null : <String, String>{'after': '$after'},
    );
    final List<ChatMessage> messages = _list(data).map(ChatMessage.fromJson).toList();
    _noteMessages(submissionId, messages, fullThread: after == null);
    return messages;
  }

  Future<ChatMessage> sendMessage(int submissionId, String body) async {
    final Object? data = await _api.post(
      '/api/submissions/$submissionId/messages/',
      <String, dynamic>{'body': body.trim()},
    );
    final ChatMessage sent = ChatMessage.fromJson(data as Map<String, dynamic>);
    _noteMessages(submissionId, <ChatMessage>[sent]);
    return sent;
  }

  /// Keeps the conversation list's preview in step with what the chat screen sees.
  void _noteMessages(int submissionId, List<ChatMessage> messages, {bool fullThread = false}) {
    if (messages.isEmpty) return;
    final int index = _submissions.indexWhere((Submission s) => s.id == submissionId);
    if (index < 0) return;
    final Submission current = _submissions[index];
    final ChatMessage newest =
        messages.reduce((ChatMessage a, ChatMessage b) => a.id >= b.id ? a : b);
    final int? knownNewest = current.lastMessage?.id;
    if (knownNewest != null && knownNewest >= newest.id) return;
    final int added = fullThread
        ? messages.length - current.messageCount
        : messages.where((ChatMessage m) => knownNewest == null || m.id > knownNewest).length;
    _submissions = <Submission>[..._submissions]
      ..[index] = current.withNewMessages(added < 0 ? 0 : added, newest);
    notifyListeners();
  }

  /// The photo's bytes, fetched with the farmer's credentials (photos are private).
  Future<Uint8List> imageBytes(String url) => _api.getBytes(url);

  static Iterable<Map<String, dynamic>> _list(Object? data) {
    if (data is! List) return const <Map<String, dynamic>>[];
    return data.whereType<Map<dynamic, dynamic>>().map(Map<String, dynamic>.from);
  }
}
