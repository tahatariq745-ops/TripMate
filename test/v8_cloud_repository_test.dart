import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tripmate/data/cloud_repository.dart';

// Implements SDK interfaces only. No real client, network, token or account.
class TestAuth implements GoTrueClient {
  Session? session;
  Completer<Session?>? waiting;
  @override
  Session? get currentSession => session;
  @override
  User? get currentUser => session?.user;
  @override
  Future<Session?> getSession() async =>
      waiting == null ? session : await waiting!.future;
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Unused SDK method');
}

class TestRpc<T> implements PostgrestFilterBuilder<T> {
  TestRpc(this.future, this.headers, this.onHeader);
  final Future<T> future;
  final Map<String, String> headers;
  final void Function()? onHeader;
  @override
  PostgrestFilterBuilder<T> setHeader(String key, String value) {
    headers[key] = value;
    onHeader?.call();
    return this;
  }

  @override
  Future<T> timeout(Duration limit, {FutureOr<T> Function()? onTimeout}) =>
      future.timeout(limit, onTimeout: onTimeout);
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Unused RPC method');
}

class TestClient implements SupabaseClient {
  TestClient(this.auth);
  @override
  final TestAuth auth;
  int calls = 0;
  @override
  final headers = <String, String>{};
  void Function()? onHeader;
  @override
  PostgrestFilterBuilder<T> rpc<T>(
    String fn, {
    Map<String, dynamic>? params,
    dynamic get = false,
  }) {
    calls++;
    return TestRpc(
      Future<T>.value(<String, dynamic>{'revision': 1} as T),
      headers,
      onHeader,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Unused SDK method');
}

Session session(String id) => Session(
  accessToken: 'synthetic-token-for-$id',
  refreshToken: 'synthetic-refresh',
  tokenType: 'bearer',
  user: User(
    id: id,
    appMetadata: const {},
    userMetadata: const {},
    aud: 'authenticated',
    createdAt: '2026-12-13T00:00:00Z',
  ),
);

void main() {
  test('A request carries the starting account token explicitly', () async {
    final auth = TestAuth()..session = session('A');
    final client = TestClient(auth);
    final repository = SupabaseTravelCloudRepository(client);
    addTearDown(repository.dispose);
    await repository.savePreferences(
      document: {'favorites': [], 'hiddenDestinations': [], 'darkMode': false},
      expectedRevision: 0,
    );
    expect(client.headers['Authorization'], 'Bearer synthetic-token-for-A');
    expect(client.calls, 1);
  });
  test(
    'Changing accounts while session refresh is pending sends no RPC',
    () async {
      final auth = TestAuth()
        ..session = session('A')
        ..waiting = Completer<Session?>();
      final client = TestClient(auth);
      final repository = SupabaseTravelCloudRepository(client);
      addTearDown(repository.dispose);
      final request = repository.fetchSnapshot();
      final rejected = expectLater(
        request,
        throwsA(
          isA<CloudFailure>().having((e) => e.code, 'code', 'account_changed'),
        ),
      );
      auth.session = session('B');
      auth.waiting!.complete(session('A'));
      await rejected;
      expect(client.calls, 0);
    },
  );
  test(
    'A late switch cannot repin an in-flight draft to the new account',
    () async {
      final auth = TestAuth()..session = session('A');
      final client = TestClient(auth)
        ..onHeader = () {
          auth.session = session('B');
        };
      final repository = SupabaseTravelCloudRepository(client);
      addTearDown(repository.dispose);
      await expectLater(
        repository.saveTrip(id: 'draft', document: {}, expectedRevision: 0),
        throwsA(
          isA<CloudFailure>().having((e) => e.code, 'code', 'account_changed'),
        ),
      );
      expect(client.headers['Authorization'], 'Bearer synthetic-token-for-A');
      expect(client.calls, 1);
    },
  );
  test('Raw database details never become user-facing failures', () {
    const raw = PostgrestException(
      message: 'TM_SETTLED_EXPENSE_LOCKED secret details',
      code: 'P0001',
      details: 'internal data',
    );
    final error = cloudFailure(raw);
    expect(error.code, 'settled_expense_locked');
    expect(error.message, isNot(contains('secret')));
    expect(error.message, isNot(contains('internal')));
  });
}
