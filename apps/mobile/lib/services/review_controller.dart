import 'dart:io';

import 'package:flutter/foundation.dart';

import '../core/app_config.dart';
import '../models/chat_message.dart';
import '../models/diagnosis.dart';
import '../models/review_request.dart';
import 'auth_controller.dart';
import 'local_store.dart';
import 'ml_service.dart';

/// Runs a diagnosis for an image. Defaults to the real ML service and is
/// injectable so offline/retry behaviour can be tested without a live server.
typedef DiagnosisPredictor = Future<Diagnosis?> Function(File image);

/// Owns sickness-review requests and expert chat threads.
class ReviewController extends ChangeNotifier {
  ReviewController(
    this._store,
    this._auth, {
    DiagnosisPredictor? predictor,
  }) : _predictor = predictor ?? MlService.predict;

  final LocalStore _store;
  final AuthController _auth;
  final DiagnosisPredictor _predictor;

  static const String _requestsKey = 'agrisense.requests';
  static const String _messagesPrefix = 'agrisense.messages.';

  /// Chat threads are namespaced per user so two accounts on the same device
  /// never see each other's conversation.
  static String generalThreadIdFor(String? userId) =>
      'general_${userId ?? 'anonymous'}';

  List<ReviewRequest> _requests = <ReviewRequest>[];
  bool _loading = false;
  bool _submitting = false;
  bool _syncing = false;
  final Set<String> _retryingIds = <String>{};
  DateTime? _lastSyncAttempt;
  String? _error;
  String? _notice;
  int _counter = 0;

  List<ReviewRequest> get requests => List<ReviewRequest>.unmodifiable(_requests);
  bool get loading => _loading;
  bool get submitting => _submitting;
  bool get syncing => _syncing;
  DateTime? get lastSyncAttempt => _lastSyncAttempt;
  String? get error => _error;
  String? get notice => _notice;

  bool isRetrying(String requestId) => _retryingIds.contains(requestId);

  int get total => _requests.length;
  int get pendingCount =>
      _requests.where((ReviewRequest r) => r.status == RequestStatus.pending).length;
  int get diagnosedCount => _requests
      .where((ReviewRequest r) =>
          r.status == RequestStatus.diagnosed || r.status == RequestStatus.reviewed)
      .length;

  ReviewRequest? findById(String id) {
    for (final ReviewRequest request in _requests) {
      if (request.id == id) return request;
    }
    return null;
  }

  /// Drops in-memory state when the signed-in account changes, so one farmer
  /// never briefly sees another farmer's requests.
  void clear() {
    _requests = <ReviewRequest>[];
    notifyListeners();
  }

  Future<void> load() async {
    final user = _auth.user;
    if (user == null) {
      _requests = <ReviewRequest>[];
      notifyListeners();
      return;
    }
    _loading = true;
    notifyListeners();

    final List<ReviewRequest> all = _store
        .readList(_requestsKey)
        .map(ReviewRequest.fromJson)
        .where((ReviewRequest r) => r.farmerId == user.id)
        .toList()
      ..sort((ReviewRequest a, ReviewRequest b) =>
          b.createdAt.compareTo(a.createdAt));

    _requests = all;
    _loading = false;
    notifyListeners();
  }

  /// Retries the AI diagnosis for requests that were queued while the ML
  /// service was unreachable. Called on app resume, periodically, and on
  /// pull-to-refresh, so a submission created offline is diagnosed as soon as
  /// connectivity returns.
  Future<void> syncPendingDiagnoses({bool force = false}) async {
    if (_syncing || !AppConfig.usesMl) return;

    final DateTime now = DateTime.now();
    if (!force &&
        _lastSyncAttempt != null &&
        now.difference(_lastSyncAttempt!).inSeconds < 30) {
      return;
    }

    final List<ReviewRequest> pending = _requests
        .where((ReviewRequest r) =>
            r.status == RequestStatus.pending &&
            r.diagnosis == null &&
            r.imagePath != null &&
            File(r.imagePath!).existsSync())
        .toList();
    if (pending.isEmpty) return;

    _syncing = true;
    _lastSyncAttempt = now;
    bool changed = false;

    for (final ReviewRequest request in pending) {
      try {
        final Diagnosis? diagnosis =
            await _predictor(File(request.imagePath!));
        if (diagnosis == null) continue;
        await _replaceRequest(
          request.copyWith(
            status: RequestStatus.diagnosed,
            diagnosis: diagnosis,
            updatedAt: DateTime.now(),
          ),
        );
        changed = true;
      } catch (_) {
        // Still offline or the service is down: keep it pending, retry later.
      }
    }

    _syncing = false;
    if (changed) {
      await load();
    } else {
      notifyListeners();
    }
  }

  /// Retries the AI diagnosis for one pending request. Returns `true` when a
  /// real diagnosis was attached. The request stays queued for expert review on
  /// failure, so the farmer never sees a fabricated result.
  Future<bool> retryDiagnosis(String requestId) async {
    if (!AppConfig.usesMl || _retryingIds.contains(requestId)) return false;

    final ReviewRequest? request = findById(requestId);
    final String? imagePath = request?.imagePath;
    if (request == null ||
        request.status != RequestStatus.pending ||
        request.diagnosis != null ||
        imagePath == null ||
        !File(imagePath).existsSync()) {
      return false;
    }

    _retryingIds.add(requestId);
    _lastSyncAttempt = DateTime.now();
    notifyListeners();

    try {
      final Diagnosis? diagnosis = await _predictor(File(imagePath));
      if (diagnosis == null) return false;
      await _replaceRequest(
        request.copyWith(
          status: RequestStatus.diagnosed,
          diagnosis: diagnosis,
          updatedAt: DateTime.now(),
        ),
      );
      await load();
      return true;
    } catch (_) {
      return false;
    } finally {
      _retryingIds.remove(requestId);
      notifyListeners();
    }
  }

  Future<void> _replaceRequest(ReviewRequest updated) async {
    final List<Map<String, dynamic>> all = _store.readList(_requestsKey);
    final int index =
        all.indexWhere((Map<String, dynamic> r) => r['id'] == updated.id);
    if (index < 0) return;
    all[index] = updated.toJson();
    await _store.writeList(_requestsKey, all);
  }

  /// Persist a new request and, when the ML service is reachable, attach a real
  /// diagnosis. If the service is unavailable the request is queued for expert
  /// review instead of inventing a prediction.
  Future<ReviewRequest?> createRequest({
    required String crop,
    required String region,
    required String symptoms,
    required String? imagePath,
  }) async {
    final user = _auth.user;
    if (user == null) {
      _error = 'You must be signed in to submit a request.';
      notifyListeners();
      return null;
    }

    _submitting = true;
    _error = null;
    _notice = null;
    notifyListeners();

    Diagnosis? diagnosis;
    String status = RequestStatus.pending;
    String? notice;

    if (imagePath != null && AppConfig.usesMl) {
      try {
        diagnosis = await _predictor(File(imagePath));
        if (diagnosis != null) {
          status = RequestStatus.diagnosed;
        }
      } catch (_) {
        _lastSyncAttempt = DateTime.now();
        notice = 'The AI service is unavailable, so your request was queued for '
            'expert review.';
      }
    } else {
      notice = 'Your request was queued for expert review.';
    }

    final DateTime now = DateTime.now();
    final ReviewRequest request = ReviewRequest(
      id: _newId('r'),
      farmerId: user.id,
      farmerName: user.fullName,
      crop: crop,
      region: region,
      symptoms: symptoms.trim(),
      imagePath: imagePath,
      status: status,
      diagnosis: diagnosis,
      createdAt: now,
      updatedAt: now,
    );

    final List<Map<String, dynamic>> all = _store.readList(_requestsKey)
      ..add(request.toJson());
    await _store.writeList(_requestsKey, all);

    _submitting = false;
    _notice = notice;
    await load();
    return request;
  }

  Future<ChatMessage> addMessage(
    String threadId, {
    required String text,
    required bool isExpert,
    String? senderName,
    String? senderId,
  }) async {
    final user = _auth.user;
    final ChatMessage message = ChatMessage(
      id: _newId('m'),
      threadId: threadId,
      senderId: senderId ?? (isExpert ? 'expert' : (user?.id ?? 'anonymous')),
      senderName: senderName ??
          (isExpert ? 'AgriSense Expert' : (user?.fullName ?? 'Farmer')),
      isExpert: isExpert,
      text: text.trim(),
      createdAt: DateTime.now(),
    );

    final String key = '$_messagesPrefix$threadId';
    final List<Map<String, dynamic>> all = _store.readList(key)
      ..add(message.toJson());
    await _store.writeList(key, all);
    notifyListeners();
    return message;
  }

  List<ChatMessage> messagesFor(String threadId) {
    final List<ChatMessage> messages = _store
        .readList('$_messagesPrefix$threadId')
        .map(ChatMessage.fromJson)
        .toList()
      ..sort((ChatMessage a, ChatMessage b) =>
          a.createdAt.compareTo(b.createdAt));
    return messages;
  }

  void clearError() {
    if (_error == null) return;
    _error = null;
    notifyListeners();
  }

  String _newId(String prefix) =>
      '${prefix}_${DateTime.now().microsecondsSinceEpoch}_${_counter++}';
}
