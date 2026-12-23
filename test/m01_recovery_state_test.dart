import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tripmate/auth/password_recovery_state.dart';

const _key = 'tripmate-test-project-recovery';
final _start = DateTime.utc(2026, 12, 12, 10);

class _MemoryStorage extends GotrueAsyncStorage {
  final values = <String, String>{};
  final operations = <String>[];
  Completer<void>? blockNextSet;
  Completer<String?>? pendingRead;
  bool failReads = false;
  bool failWrites = false;

  @override
  Future<String?> getItem({required String key}) async {
    if (failReads) throw StateError('Storage unavailable');
    if (pendingRead != null) return pendingRead!.future;
    return values[key];
  }

  @override
  Future<void> setItem({required String key, required String value}) async {
    final barrier = blockNextSet;
    blockNextSet = null;
    if (barrier != null) await barrier.future;
    if (failWrites) throw StateError('Storage unavailable');
    values[key] = value;
    operations.add('set');
  }

  @override
  Future<void> removeItem({required String key}) async {
    if (failWrites) throw StateError('Storage unavailable');
    values.remove(key);
    operations.add('remove');
  }
}

Session _session({
  String userId = 'user-a',
  String? sessionId = 'session-a',
  int revision = 1,
  String? token,
}) {
  String segment(Object data) =>
      base64Url.encode(utf8.encode(jsonEncode(data))).replaceAll('=', '');
  final jwt =
      '${segment({'alg': 'HS256', 'typ': 'JWT'})}.'
      '${segment({'sub': userId, 'session_id': ?sessionId, 'iat': revision})}.'
      'test-signature';
  return Session(
    accessToken: token ?? jwt,
    refreshToken: 'test-refresh-token-$userId',
    tokenType: 'bearer',
    user: User(
      id: userId,
      appMetadata: const {},
      userMetadata: const {},
      aud: 'authenticated',
      email: '$userId@example.com',
      createdAt: _start.toIso8601String(),
    ),
  );
}

PasswordRecoveryState _tracker(
  _MemoryStorage storage, {
  DateTime Function()? clock,
}) => PasswordRecoveryState(
  storage: storage,
  storageKey: _key,
  clock: clock ?? () => _start,
);

void main() {
  test(
    'An ordinary or absent session never establishes recovery state',
    () async {
      final storage = _MemoryStorage();
      final state = _tracker(storage);
      await state.load();
      final session = _session();
      // The tracker accepts no query marker as evidence of a recovery callback.
      state.observe(AuthState(AuthChangeEvent.initialSession, session));
      state.reconcile(session);
      expect(state.matches(session), isFalse);
      expect(state.matches(null), isFalse);
      expect(PasswordRecoveryState.sessionIdFor(session), 'session-a');
      expect(
        PasswordRecoveryState.sessionIdFor(_session(token: 'not.a.jwt')),
        isNull,
      );
      await state.settled;
      expect(storage.values, isEmpty);
    },
  );

  test(
    'Real recovery survives refresh and profile updates without extending TTL',
    () async {
      final storage = _MemoryStorage();
      var now = _start;
      final state = _tracker(storage, clock: () => now);
      await state.load();
      final original = _session();
      state.observe(AuthState(AuthChangeEvent.passwordRecovery, original));
      expect(state.matches(original), isTrue);
      await state.settled;
      final saved = storage.values[_key]!;
      final record = jsonDecode(saved) as Map<String, dynamic>;
      expect(record.keys.toSet(), {
        'version',
        'userId',
        'sessionId',
        'createdAt',
      });
      expect(saved, isNot(contains(original.accessToken)));
      expect(saved, isNot(contains(original.refreshToken!)));

      now = now.add(const Duration(minutes: 30));
      // Bootstrap and repository can both observe this replayed SDK event.
      state.observe(AuthState(AuthChangeEvent.passwordRecovery, original));
      final refreshed = _session(revision: 2);
      state.observe(AuthState(AuthChangeEvent.tokenRefreshed, refreshed));
      state.observe(AuthState(AuthChangeEvent.userUpdated, refreshed));
      expect(state.matches(refreshed), isTrue);
      await state.settled;
      expect(storage.operations, ['set']);
      expect(storage.values[_key], saved);

      now = _start.add(const Duration(hours: 1));
      expect(state.matches(refreshed), isFalse);
      state.observe(AuthState(AuthChangeEvent.passwordRecovery, original));
      expect(state.matches(original), isFalse);
      state.reconcile(refreshed);
      await state.settled;
      expect(storage.values, isEmpty);
      state.observe(AuthState(AuthChangeEvent.passwordRecovery, original));
      expect(state.matches(original), isFalse);
    },
  );

  test('Reload restores only the exact user and SDK session', () async {
    final storage = _MemoryStorage();
    final original = _tracker(storage);
    await original.load();
    final session = _session();
    original.observe(AuthState(AuthChangeEvent.passwordRecovery, session));
    await original.settled;
    final saved = storage.values[_key]!;

    final restored = _tracker(storage);
    await restored.load();
    restored.observe(AuthState(AuthChangeEvent.initialSession, session));
    expect(restored.matches(session), isTrue);
    expect(restored.matches(_session(revision: 3)), isTrue);

    for (final different in [
      _session(userId: 'user-b'),
      _session(sessionId: 'new-session-for-same-user'),
    ]) {
      final otherStorage = _MemoryStorage()..values[_key] = saved;
      final candidate = _tracker(otherStorage);
      await candidate.load();
      expect(candidate.matches(different), isFalse);
      candidate.reconcile(different);
      await candidate.settled;
      expect(otherStorage.values, isEmpty);
      expect(candidate.matches(session), isFalse);
    }
  });

  test(
    'Sign out, ordinary sign in and successful-flow clear remove recovery',
    () async {
      final storage = _MemoryStorage();
      final state = _tracker(storage);
      await state.load();
      for (final event in [
        AuthChangeEvent.signedOut,
        AuthChangeEvent.signedIn,
      ]) {
        final session = _session(revision: event.index + 10);
        state.observe(AuthState(AuthChangeEvent.passwordRecovery, session));
        expect(state.matches(session), isTrue);
        state.observe(
          AuthState(event, event == AuthChangeEvent.signedOut ? null : session),
        );
        expect(state.matches(session), isFalse);
        await state.settled;
        expect(storage.values, isEmpty);
        state.observe(AuthState(AuthChangeEvent.passwordRecovery, session));
        expect(state.matches(session), isFalse);
      }
      final session = _session(revision: 100);
      state.observe(AuthState(AuthChangeEvent.passwordRecovery, session));
      state.clear();
      state.observe(AuthState(AuthChangeEvent.passwordRecovery, session));
      await state.settled;
      expect(state.matches(session), isFalse);
      expect(storage.values, isEmpty);
    },
  );

  test('Malformed, expired and future-dated saved flags fail closed', () async {
    for (final encoded in [
      'not json',
      '[]',
      jsonEncode({'version': 1, 'userId': 'user-a'}),
      jsonEncode({
        'version': 1,
        'userId': 'user-a',
        'sessionId': 'session-a',
        'createdAt': 'not a timestamp',
      }),
      for (final created in [
        _start.subtract(const Duration(hours: 1)),
        _start.add(const Duration(minutes: 1)),
      ])
        jsonEncode({
          'version': 1,
          'userId': 'user-a',
          'sessionId': 'session-a',
          'createdAt': created.toIso8601String(),
        }),
    ]) {
      final storage = _MemoryStorage()..values[_key] = encoded;
      final state = _tracker(storage);
      await state.load();
      expect(state.matches(_session()), isFalse);
      await state.settled;
      expect(storage.values, isEmpty);
    }
  });

  test(
    'Serialized writes keep the newest callback after a delayed clear',
    () async {
      final barrier = Completer<void>();
      final storage = _MemoryStorage()..blockNextSet = barrier;
      final state = _tracker(storage);
      await state.load();
      final first = _session();
      final second = _session(userId: 'user-b', sessionId: 'session-b');
      state.observe(AuthState(AuthChangeEvent.passwordRecovery, first));
      await Future<void>.delayed(Duration.zero);
      state.clear();
      state.observe(AuthState(AuthChangeEvent.passwordRecovery, second));
      expect(state.matches(first), isFalse);
      expect(state.matches(second), isTrue);
      expect(storage.values, isEmpty);
      barrier.complete();
      await state.settled;
      expect(storage.operations, ['set', 'remove', 'set']);
      final saved = jsonDecode(storage.values[_key]!) as Map<String, dynamic>;
      expect(saved['userId'], 'user-b');
      expect(saved['sessionId'], 'session-b');
    },
  );

  test('A callback without session_id is usable only in memory for its exact token', () async {
    final storage = _MemoryStorage();
    final state = _tracker(storage);
    await state.load();
    final session = _session(sessionId: null);
    state.observe(AuthState(AuthChangeEvent.passwordRecovery, session));
    expect(state.matches(session), isTrue);
    expect(state.matches(_session(sessionId: null, revision: 2)), isFalse);
    await state.settled;
    expect(storage.values, isEmpty);
    final restored = _tracker(storage);
    await restored.load();
    expect(restored.matches(session), isFalse);
  });

  test(
    'Late storage reads cannot overwrite a new actual recovery callback',
    () async {
      final read = Completer<String?>();
      final storage = _MemoryStorage()..pendingRead = read;
      final state = _tracker(storage);
      final loading = state.load();
      final current = _session(userId: 'user-b', sessionId: 'session-b');
      state.observe(AuthState(AuthChangeEvent.passwordRecovery, current));
      read.complete(
        jsonEncode({
          'version': 1,
          'userId': 'user-a',
          'sessionId': 'session-a',
          'createdAt': _start.toIso8601String(),
        }),
      );
      await loading;
      await state.settled;
      expect(state.matches(current), isTrue);
      expect(state.matches(_session()), isFalse);
      expect(jsonDecode(storage.values[_key]!)['userId'], 'user-b');
    },
  );

  test(
    'Storage failures never manufacture recovery or throw unhandled writes',
    () async {
      final storage = _MemoryStorage()
        ..failReads = true
        ..failWrites = true;
      final state = _tracker(storage);
      await state.load();
      final session = _session();
      expect(state.matches(session), isFalse);
      state.observe(AuthState(AuthChangeEvent.passwordRecovery, session));
      await state.settled;
      expect(state.matches(session), isTrue);
      state.clear();
      await state.settled;
      expect(state.matches(session), isFalse);
    },
  );
}
