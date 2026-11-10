import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../models/app_user.dart';
import 'local_store.dart';

/// Owns authentication state for the whole app.
///
/// The demo build stores accounts locally (password hashed with a per-user
/// salt). When `AppConfig.apiBaseUrl` is set, the same controller can be wired
/// to the Django backend's `/auth` endpoints via `ApiClient`.
class AuthController extends ChangeNotifier {
  AuthController(this._store);

  final LocalStore _store;

  static const String _usersKey = 'agrisense.users';
  static const String _sessionKey = 'agrisense.session';

  AppUser? _user;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  AppUser? get user => _user;
  bool get loading => _loading;
  bool get busy => _busy;
  String? get error => _error;
  bool get isAuthenticated => _user != null;

  void clearError() {
    if (_error == null) return;
    _error = null;
    notifyListeners();
  }

  Future<void> restoreSession() async {
    _loading = true;
    final String? id = _store.readString(_sessionKey);
    if (id != null && id.isNotEmpty) {
      final Map<String, dynamic>? record = _findRecordById(id);
      if (record != null) {
        _user = AppUser.fromJson(record);
      }
    }
    _loading = false;
    notifyListeners();
  }

  Future<bool> signup({
    required String fullName,
    required String email,
    required String phone,
    required String region,
    required String password,
  }) async {
    _busy = true;
    _error = null;
    notifyListeners();
    await Future<void>.delayed(const Duration(milliseconds: 350));

    final String normalized = email.trim().toLowerCase();
    if (_findRecordByEmail(normalized) != null) {
      _error = 'An account with this email already exists.';
      _busy = false;
      notifyListeners();
      return false;
    }

    final String salt = _randomSalt();
    final AppUser user = AppUser(
      id: _newId(),
      fullName: fullName.trim(),
      email: normalized,
      phone: phone.trim(),
      region: region.trim(),
      role: 'farmer',
      createdAt: DateTime.now(),
    );

    final List<Map<String, dynamic>> records = _records()
      ..add(<String, dynamic>{
        ...user.toJson(),
        'passwordHash': _hash(password, salt),
        'salt': salt,
      });
    await _store.writeList(_usersKey, records);
    await _store.writeString(_sessionKey, user.id);

    _user = user;
    _busy = false;
    notifyListeners();
    return true;
  }

  Future<bool> login(String email, String password) async {
    _busy = true;
    _error = null;
    notifyListeners();
    await Future<void>.delayed(const Duration(milliseconds: 350));

    final String normalized = email.trim().toLowerCase();
    final Map<String, dynamic>? record = _findRecordByEmail(normalized);
    if (record == null) {
      _error = 'No account found for that email.';
      _busy = false;
      notifyListeners();
      return false;
    }

    final String salt = record['salt'] as String? ?? '';
    final String expected = record['passwordHash'] as String? ?? '';
    if (_hash(password, salt) != expected) {
      _error = 'Incorrect password. Please try again.';
      _busy = false;
      notifyListeners();
      return false;
    }

    final AppUser user = AppUser.fromJson(record);
    await _store.writeString(_sessionKey, user.id);
    _user = user;
    _busy = false;
    notifyListeners();
    return true;
  }

  /// Convenience for demos: creates (or reuses) a ready-made farmer account.
  Future<bool> loginDemo() async {
    const String email = 'demo@agrisense.app';
    const String password = 'demo1234';
    if (_findRecordByEmail(email) == null) {
      return signup(
        fullName: 'Demo Farmer',
        email: email,
        phone: '+212 600 000 000',
        region: 'Souss-Massa',
        password: password,
      );
    }
    return login(email, password);
  }

  Future<bool> updateProfile({
    required String fullName,
    required String phone,
    required String region,
  }) async {
    final AppUser? current = _user;
    if (current == null) return false;

    _busy = true;
    notifyListeners();
    final AppUser updated = current.copyWith(
      fullName: fullName.trim(),
      phone: phone.trim(),
      region: region.trim(),
    );

    final List<Map<String, dynamic>> records = _records();
    final int index = records.indexWhere((Map<String, dynamic> r) => r['id'] == current.id);
    if (index >= 0) {
      records[index] = <String, dynamic>{...records[index], ...updated.toJson()};
      await _store.writeList(_usersKey, records);
    }

    _user = updated;
    _busy = false;
    notifyListeners();
    return true;
  }

  Future<void> logout() async {
    await _store.remove(_sessionKey);
    _user = null;
    _error = null;
    notifyListeners();
  }

  // --- internals -----------------------------------------------------------

  List<Map<String, dynamic>> _records() => _store.readList(_usersKey);

  Map<String, dynamic>? _findRecordByEmail(String email) {
    for (final Map<String, dynamic> record in _records()) {
      if ((record['email'] as String? ?? '').toLowerCase() == email) {
        return record;
      }
    }
    return null;
  }

  Map<String, dynamic>? _findRecordById(String id) {
    for (final Map<String, dynamic> record in _records()) {
      if (record['id'] == id) return record;
    }
    return null;
  }

  String _hash(String password, String salt) =>
      sha256.convert(utf8.encode('$salt::$password')).toString();

  String _randomSalt() {
    final Random random = Random.secure();
    return List<int>.generate(16, (_) => random.nextInt(256))
        .map((int b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
  }

  String _newId() => 'u_${DateTime.now().microsecondsSinceEpoch}';
}
