import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Remembers which SDK session entered the password-recovery screen.
///
/// This is routing state, not authentication: Supabase still authorizes the
/// actual password update. A URL such as `?flow=recovery` never creates a grant.
/// Persisted records contain only a user ID, session ID and timestamp.
class PasswordRecoveryState {
  PasswordRecoveryState({
    this.storage,
    this.storageKey = 'tripmate_recovery',
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final GotrueAsyncStorage? storage;
  final String storageKey;
  final DateTime Function() _clock;
  static const _lifetime = Duration(hours: 1);

  _RecoveryRecord? _record;
  String? _memoryToken;
  String? _lastRecoveryToken;
  Future<void>? _loading;
  Future<void> _writes = Future<void>.value();
  int _generation = 0;

  /// Load before starting Supabase initialization and attaching its listener.
  /// The record remains only a candidate until it matches an SDK session.
  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    final target = storage;
    if (target == null) return;
    final generation = _generation;
    String? encoded;
    try {
      encoded = await target.getItem(key: storageKey);
    } catch (_) {
      // Storage failure cannot establish a recovery state.
      return;
    }
    // An actual callback observed during loading takes precedence over disk.
    if (generation != _generation || encoded == null) return;
    final record = _RecoveryRecord.decode(encoded);
    if (record == null || !_fresh(record)) {
      clear();
      return;
    }
    _record = record;
  }

  /// Observe both the early bootstrap subscription and later live events.
  /// Duplicate delivery of the same recovery event is harmless.
  void observe(AuthState state) {
    if (state.event == AuthChangeEvent.signedOut ||
        state.event == AuthChangeEvent.signedIn) {
      clear();
      return;
    }
    final session = state.session;
    if (state.event != AuthChangeEvent.passwordRecovery) {
      reconcile(session);
      return;
    }
    if (session == null ||
        session.user.id.isEmpty ||
        session.accessToken.isEmpty) {
      clear();
      return;
    }
    // Replaying the same event must not restart an expired one-hour window.
    if (_lastRecoveryToken == session.accessToken) return;

    _generation++;
    final sessionId = sessionIdFor(session);
    final record = _RecoveryRecord(
      userId: session.user.id,
      sessionId: sessionId,
      createdAt: _clock().toUtc(),
    );
    _record = record;
    _lastRecoveryToken = session.accessToken;
    // Legacy/opaque tokens can continue only in this process after a real SDK
    // callback. They must never establish recovery after a reload.
    _memoryToken = sessionId == null ? session.accessToken : null;
    _persist(sessionId == null ? null : record.encode());
  }

  /// Reject an old record when the SDK account/session changes or TTL expires.
  /// Refresh and profile updates keep the flag only for the same session ID.
  void reconcile(Session? session) {
    if (_record != null && !matches(session)) clear();
  }

  /// Does not inspect URL markers or claim that a decoded JWT is verified.
  /// Token expiration is handled by the app's separate session-refresh gate.
  bool matches(Session? session) {
    final record = _record;
    if (session == null ||
        record == null ||
        !_fresh(record) ||
        record.userId != session.user.id) {
      return false;
    }
    final sessionId = record.sessionId;
    if (sessionId != null) return sessionIdFor(session) == sessionId;
    return _memoryToken != null && _memoryToken == session.accessToken;
  }

  bool _fresh(_RecoveryRecord record) {
    final elapsed = _clock().toUtc().difference(record.createdAt);
    return !elapsed.isNegative && elapsed < _lifetime;
  }

  /// Call after successful password update or an explicit exit from recovery.
  void clear() {
    _generation++;
    _record = null;
    _memoryToken = null;
    // Keep the last event token only in memory as a replay guard. Clearing or
    // completing a flow must not let a late duplicate SDK event reopen it.
    _persist(null);
  }

  /// Await pending writes before disposing the owner or testing persisted state.
  Future<void> get settled => _writes;

  void _persist(String? encoded) {
    final target = storage;
    if (target == null) return;
    // Capture the intended value for each operation. Serial execution prevents
    // an older removal from deleting a newer callback's saved state.
    _writes = _writes.then((_) async {
      try {
        if (encoded == null) {
          await target.removeItem(key: storageKey);
        } else {
          await target.setItem(key: storageKey, value: encoded);
        }
      } catch (_) {
        // Confirmed in-memory recovery still works if browser storage fails.
        // A future load fails closed unless it finds a complete matching record.
      }
    });
  }

  /// Extract a session identifier solely to bind local UI state to the SDK
  /// session. Decoding a JWT does not validate its signature or permissions.
  static String? sessionIdFor(Session session) {
    try {
      final parts = session.accessToken.split('.');
      if (parts.length != 3) return null;
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      if (payload is! Map<String, dynamic>) return null;
      final value = payload['session_id'];
      return value is String && value.trim().isNotEmpty ? value : null;
    } catch (_) {
      return null;
    }
  }
}

class _RecoveryRecord {
  const _RecoveryRecord({
    required this.userId,
    required this.sessionId,
    required this.createdAt,
  });

  final String userId;
  final String? sessionId;
  final DateTime createdAt;

  String encode() => jsonEncode({
    'version': 1,
    'userId': userId,
    'sessionId': sessionId,
    'createdAt': createdAt.toIso8601String(),
  });

  static _RecoveryRecord? decode(String encoded) {
    try {
      final data = jsonDecode(encoded);
      if (data is! Map<String, dynamic> || data['version'] != 1) return null;
      final userId = data['userId'];
      final sessionId = data['sessionId'];
      final timestamp = data['createdAt'];
      if (userId is! String ||
          userId.trim().isEmpty ||
          sessionId is! String ||
          sessionId.trim().isEmpty ||
          timestamp is! String) {
        return null;
      }
      final createdAt = DateTime.tryParse(timestamp);
      if (createdAt == null) return null;
      return _RecoveryRecord(
        userId: userId,
        sessionId: sessionId,
        createdAt: createdAt.toUtc(),
      );
    } catch (_) {
      return null;
    }
  }
}
