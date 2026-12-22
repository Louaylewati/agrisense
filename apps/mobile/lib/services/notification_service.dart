import 'dart:ui' show Locale;

import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../core/firebase_setup.dart';
import '../firebase_options.dart';
import '../l10n/app_localizations.dart';
import 'api_client.dart';
import 'auth_controller.dart';

/// What a notification is about, and so which screen a tap opens.
class NotificationTarget {
  const NotificationTarget({required this.type, required this.submissionId});

  /// `submission_received`, `diagnosis_ready`, `review_done` or `new_message`.
  final String type;
  final int submissionId;

  bool get opensChat => type == 'new_message';

  static NotificationTarget? fromData(Map<String, dynamic> data) {
    final int? id = int.tryParse('${data['submission_id']}');
    if (id == null) return null;
    return NotificationTarget(type: '${data['type'] ?? ''}', submissionId: id);
  }

  String toPayload() => '$type|$submissionId';

  static NotificationTarget? fromPayload(String? payload) {
    final List<String> parts = (payload ?? '').split('|');
    if (parts.length != 2) return null;
    final int? id = int.tryParse(parts[1]);
    return id == null ? null : NotificationTarget(type: parts[0], submissionId: id);
  }
}

enum PushStatus { unavailable, denied, enabled }

/// Runs in a background isolate when a push arrives while the app is not in
/// the foreground. The system tray shows notification messages by itself; the
/// app reloads its data when it resumes.
@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  }
}

/// Push notifications with Firebase Cloud Messaging.
///
/// - The server sends them (request received, diagnosis ready, agronomist
///   review, new reply) to every phone registered for the farmer.
/// - In the foreground FCM shows nothing, so the message is displayed with a
///   local notification, and screens are told to refresh.
/// - Tapping a notification (foreground, background or from a closed app)
///   opens the case or its conversation.
class NotificationService implements SessionHooks {
  NotificationService(this._api, {required this.languageCode});

  final ApiClient _api;

  /// The app's current language, sent with the device so pushes match it.
  final String Function() languageCode;

  static const String channelId = 'agrisense_updates';

  final FlutterLocalNotificationsPlugin _local = FlutterLocalNotificationsPlugin();
  final StreamController<NotificationTarget> _taps = StreamController<NotificationTarget>.broadcast();
  final StreamController<NotificationTarget> _updates =
      StreamController<NotificationTarget>.broadcast();
  final List<StreamSubscription<dynamic>> _subscriptions = <StreamSubscription<dynamic>>[];

  final ValueNotifier<PushStatus> status = ValueNotifier<PushStatus>(PushStatus.unavailable);

  NotificationTarget? _pending;
  String? _token;
  bool _started = false;
  bool _signedIn = false;

  /// Taps on notifications while the app is running.
  Stream<NotificationTarget> get taps => _taps.stream;

  /// Pushes received while the app is open, so screens can refresh at once.
  Stream<NotificationTarget> get updates => _updates.stream;

  /// The notification that launched the app, if any; returned once.
  NotificationTarget? takePending() {
    final NotificationTarget? target = _pending;
    _pending = null;
    return target;
  }

  bool get _available => FirebaseSetup.ready;

  Future<void> start() async {
    if (_started || !_available) return;
    _started = true;
    try {
      await _local.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
        onDidReceiveNotificationResponse: (NotificationResponse response) {
          final NotificationTarget? target = NotificationTarget.fromPayload(response.payload);
          if (target != null) _taps.add(target);
        },
      );
      await _createChannel();

      final NotificationAppLaunchDetails? launch = await _local.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) {
        _pending = NotificationTarget.fromPayload(launch!.notificationResponse?.payload);
      }
      final RemoteMessage? initial = await FirebaseMessaging.instance.getInitialMessage();
      if (initial != null) _pending = NotificationTarget.fromData(initial.data);

      _subscriptions
        ..add(FirebaseMessaging.onMessage.listen(_showInForeground))
        ..add(FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
          final NotificationTarget? target = NotificationTarget.fromData(message.data);
          if (target != null) _taps.add(target);
        }))
        // FCM hands out this app instance's delivery ID (its Firebase Installation ID)
        // after register(), and again whenever it changes.
        ..add(FirebaseMessaging.instance.onRegistered.listen((String id) {
          _token = id;
          if (_signedIn) _register(id);
        }))
        ..add(FirebaseMessaging.instance.onUnregistered.listen((String id) {
          if (_token == id) _token = null;
        }));
      await _refreshStatus();
    } catch (error) {
      debugPrint('Push notifications are unavailable: $error');
    }
  }

  @override
  Future<void> onSignedIn() async {
    _signedIn = true;
    if (!_available) return;
    await start();
    try {
      final NotificationSettings settings = await FirebaseMessaging.instance.requestPermission();
      _setStatus(settings.authorizationStatus);
      if (status.value != PushStatus.enabled) return;
      if (_token != null) await _register(_token!);
      // The ID arrives through onRegistered, which sends it to the server.
      await FirebaseMessaging.instance.register();
    } catch (error) {
      debugPrint('Could not register for push notifications: $error');
    }
  }

  @override
  Future<void> onSigningOut() async {
    _signedIn = false;
    final String? token = _token;
    if (token == null) return;
    try {
      await _api.post('/api/auth/devices/unregister/', <String, dynamic>{'token': token});
    } on ApiException {
      // The server forgets stale tokens on its own the next time a push fails.
    }
  }

  /// Re-sends the device with the new language after the farmer changes it.
  Future<void> languageChanged() async {
    await _createChannel();
    if (_signedIn && _token != null) await _register(_token!);
  }

  Future<void> _register(String token) async {
    try {
      await _api.post('/api/auth/devices/', <String, dynamic>{
        'token': token,
        'language': languageCode(),
      });
    } on ApiException catch (error) {
      debugPrint('The server did not accept the push token: ${error.message}');
    }
  }

  Future<void> _showInForeground(RemoteMessage message) async {
    final NotificationTarget? target = NotificationTarget.fromData(message.data);
    if (target != null) _updates.add(target);
    final RemoteNotification? notification = message.notification;
    if (notification == null) return;
    final AppLocalizations l = lookupAppLocalizations(Locale(languageCode()));
    await _local.show(
      id: message.messageId?.hashCode ?? DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title: notification.title,
      body: notification.body,
      payload: target?.toPayload(),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          l.notificationChannelName,
          channelDescription: l.notificationChannelDescription,
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: const DarwinNotificationDetails(),
      ),
    );
  }

  Future<void> _createChannel() async {
    if (!_started) return;
    final AppLocalizations l = lookupAppLocalizations(Locale(languageCode()));
    await _local
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(AndroidNotificationChannel(
          channelId,
          l.notificationChannelName,
          description: l.notificationChannelDescription,
          importance: Importance.high,
        ));
  }

  Future<void> _refreshStatus() async {
    final NotificationSettings settings = await FirebaseMessaging.instance.getNotificationSettings();
    _setStatus(settings.authorizationStatus);
  }

  void _setStatus(AuthorizationStatus authorization) {
    status.value = switch (authorization) {
      AuthorizationStatus.authorized || AuthorizationStatus.provisional => PushStatus.enabled,
      _ => PushStatus.denied,
    };
  }

  void dispose() {
    for (final StreamSubscription<dynamic> subscription in _subscriptions) {
      subscription.cancel();
    }
    _taps.close();
    _updates.close();
    status.dispose();
  }
}
