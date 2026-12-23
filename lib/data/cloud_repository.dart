import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Safe messages for the sync UI. Raw SQL, JWTs and credentials stay private.
class CloudFailure implements Exception {
  const CloudFailure(this.code, this.message);
  final String code;
  final String message;

  @override
  String toString() => message;
}

/// Canonical database documents use real account UUIDs, never the UI's "me".
abstract interface class TravelCloudRepository {
  Future<Map<String, dynamic>> fetchSnapshot();
  Future<Map<String, dynamic>> saveTrip({
    required String id,
    required Map<String, dynamic> document,
    required int expectedRevision,
  });
  Future<Map<String, dynamic>> savePrivate({
    required String tripId,
    required Map<String, dynamic> document,
    required int expectedRevision,
  });
  Future<Map<String, dynamic>> savePreferences({
    required Map<String, dynamic> document,
    required int expectedRevision,
  });
  Future<void> deleteTrip({required String id, required int expectedRevision});
  Future<Map<String, dynamic>> invite({
    required String tripId,
    required String email,
  });
  Future<Map<String, dynamic>> acceptInvite({required String inviteId});
  Future<void> declineInvite({required String inviteId});
  Future<void> revokeInvite({required String inviteId});
  Future<void> removeMember({required String tripId, required String userId});
  Future<Map<String, dynamic>> recordSettlement({
    required String tripId,
    required String id,
    required String fromUserId,
    required String toUserId,
    required int amount,
    String notes = '',
  });
  Future<void> confirmSettlement({required String settlementId});
  Future<void> rejectSettlement({required String settlementId});
  Stream<void> get changes;
  void dispose();
}

class SupabaseTravelCloudRepository implements TravelCloudRepository {
  SupabaseTravelCloudRepository(this.client) {
    _changes = StreamController<void>.broadcast(
      onListen: _subscribe,
      onCancel: _unsubscribe,
    );
  }

  final SupabaseClient client;
  late final StreamController<void> _changes;
  RealtimeChannel? _channel;
  bool _disposed = false;
  static const requestTimeout = Duration(seconds: 25);

  @override
  Stream<void> get changes => _changes.stream;

  void _subscribe() {
    if (_disposed || _channel != null || client.auth.currentUser == null) {
      return;
    }
    final channel = client.channel(
      'tripmate-${client.auth.currentUser!.id}-${DateTime.now().microsecondsSinceEpoch}',
    );
    for (final table in const [
      'tm_trips',
      'tm_invitations',
      'tm_settlements',
      'tm_activity_log',
    ]) {
      channel.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: table,
        callback: (_) {
          if (!_disposed) _changes.add(null);
        },
      );
    }
    _channel = channel;
    channel.subscribe((status, error) {
      if (!_disposed && status == RealtimeSubscribeStatus.subscribed) {
        _changes.add(null);
      }
      // Poll/retry in the sync controller also works when realtime is offline.
    });
  }

  void _unsubscribe() {
    final channel = _channel;
    _channel = null;
    if (channel != null) {
      unawaited(
        client.removeChannel(channel).catchError((Object _) => 'error'),
      );
    }
  }

  Future<dynamic> _rpc(
    String name, [
    Map<String, dynamic> parameters = const {},
  ]) async {
    if (_disposed || client.auth.currentSession == null) {
      throw const CloudFailure('auth_required', 'Sign in to sync your trips.');
    }
    final account = client.auth.currentUser!.id;
    try {
      // The SDK resolves a request token asynchronously. Pin this request to
      // its starting account so a late account switch cannot send A's draft
      // under B's session, even before the controller sees the auth event.
      final session = await client.auth.getSession().timeout(requestTimeout);
      if (_disposed ||
          client.auth.currentUser?.id != account ||
          session?.user.id != account) {
        throw const CloudFailure(
          'account_changed',
          'The signed-in account changed.',
        );
      }
      final value = await client
          .rpc(name, params: parameters)
          .setHeader('Authorization', 'Bearer ${session!.accessToken}')
          .timeout(requestTimeout);
      if (_disposed || client.auth.currentUser?.id != account) {
        throw const CloudFailure(
          'account_changed',
          'The signed-in account changed.',
        );
      }
      return value;
    } catch (error) {
      throw cloudFailure(error);
    }
  }

  Future<Map<String, dynamic>> _object(
    String name, [
    Map<String, dynamic> parameters = const {},
  ]) async {
    final value = await _rpc(name, parameters);
    if (value is! Map) {
      throw const CloudFailure(
        'invalid_response',
        'The server returned an incomplete response. Try syncing again.',
      );
    }
    return Map<String, dynamic>.from(value);
  }

  @override
  Future<Map<String, dynamic>> fetchSnapshot() => _object('tm_load');

  @override
  Future<Map<String, dynamic>> saveTrip({
    required String id,
    required Map<String, dynamic> document,
    required int expectedRevision,
  }) => _object('tm_save_trip', {
    'p_id': id,
    'p_document': document,
    'p_expected_revision': expectedRevision,
  });

  @override
  Future<Map<String, dynamic>> savePrivate({
    required String tripId,
    required Map<String, dynamic> document,
    required int expectedRevision,
  }) => _object('tm_save_private', {
    'p_trip_id': tripId,
    'p_document': document,
    'p_expected_revision': expectedRevision,
  });

  @override
  Future<Map<String, dynamic>> savePreferences({
    required Map<String, dynamic> document,
    required int expectedRevision,
  }) => _object('tm_save_preferences', {
    'p_document': document,
    'p_expected_revision': expectedRevision,
  });

  @override
  Future<void> deleteTrip({
    required String id,
    required int expectedRevision,
  }) async {
    await _rpc('tm_delete_trip', {
      'p_id': id,
      'p_expected_revision': expectedRevision,
    });
  }

  @override
  Future<Map<String, dynamic>> invite({
    required String tripId,
    required String email,
  }) => _object('tm_invite_member', {
    'p_trip_id': tripId,
    'p_email': email.trim().toLowerCase(),
  });

  @override
  Future<Map<String, dynamic>> acceptInvite({required String inviteId}) =>
      _object('tm_accept_invite', {'p_invite_id': inviteId});

  @override
  Future<void> declineInvite({required String inviteId}) async {
    await _rpc('tm_decline_invite', {'p_invite_id': inviteId});
  }

  @override
  Future<void> revokeInvite({required String inviteId}) async {
    await _rpc('tm_revoke_invite', {'p_invite_id': inviteId});
  }

  @override
  Future<void> removeMember({
    required String tripId,
    required String userId,
  }) async {
    await _rpc('tm_remove_member', {'p_trip_id': tripId, 'p_user_id': userId});
  }

  @override
  Future<Map<String, dynamic>> recordSettlement({
    required String tripId,
    required String id,
    required String fromUserId,
    required String toUserId,
    required int amount,
    String notes = '',
  }) => _object('tm_record_settlement', {
    'p_trip_id': tripId,
    'p_id': id,
    'p_from_user_id': fromUserId,
    'p_to_user_id': toUserId,
    'p_amount': amount,
    'p_notes': notes.trim(),
  });

  @override
  Future<void> confirmSettlement({required String settlementId}) async {
    await _rpc('tm_confirm_settlement', {'p_settlement_id': settlementId});
  }

  @override
  Future<void> rejectSettlement({required String settlementId}) async {
    await _rpc('tm_reject_settlement', {'p_settlement_id': settlementId});
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    final channel = _channel;
    if (channel != null) {
      unawaited(
        client.removeChannel(channel).catchError((Object _) => 'error'),
      );
    }
    unawaited(_changes.close());
  }
}

CloudFailure cloudFailure(Object error) {
  if (error is CloudFailure) return error;
  if (error is TimeoutException) {
    return const CloudFailure(
      'network',
      'The request is taking too long. Your unsynced edits are kept on this device; try again when connected.',
    );
  }
  if (error is PostgrestException) {
    final text = error.message;
    if (error.code == 'PGRST202' ||
        error.code == '42P01' ||
        error.code == '42883') {
      return const CloudFailure(
        'setup_required',
        'The TripMate database setup is not installed yet. Follow SETUP.md, then retry sync.',
      );
    }
    if (text.contains('TM_CONFLICT')) {
      return const CloudFailure(
        'conflict',
        'This record changed on another device. Review both versions before saving.',
      );
    }
    if (text.contains('TM_AUTH_REQUIRED') ||
        error.code == 'PGRST301' ||
        error.code == 'PGRST303') {
      return const CloudFailure(
        'auth_required',
        'Your session has ended. Sign in again to sync.',
      );
    }
    if (text.contains('TM_NOT_MEMBER')) {
      return const CloudFailure(
        'not_member',
        'This trip is no longer available to your account. Your unsynced draft is still on this device.',
      );
    }
    if (text.contains('TM_OWNER_REQUIRED') ||
        text.contains('TM_CANNOT_REMOVE_OWNER')) {
      return const CloudFailure(
        'owner_required',
        'Only the trip organizer can manage members or delete this trip.',
      );
    }
    if (text.contains('TM_MEMBER_HAS_RECORDS')) {
      return const CloudFailure(
        'member_has_records',
        'This traveller has expenses, transfers or assigned tasks. Their financial history must be preserved.',
      );
    }
    if (text.contains('TM_BALANCE_CHANGED')) {
      return const CloudFailure(
        'balance_changed',
        'The balances have changed. Refresh the trip and check the suggested transfer again.',
      );
    }
    if (text.contains('TM_SETTLED_EXPENSE_LOCKED')) {
      return const CloudFailure(
        'settled_expense_locked',
        'This expense is part of a confirmed settlement and cannot be edited or removed. You can still add new expenses.',
      );
    }
    if (text.contains('TM_RECIPIENT_REQUIRED')) {
      return const CloudFailure(
        'recipient_required',
        'Only the person receiving this transfer can confirm it.',
      );
    }
    if (text.contains('TM_SETTLEMENT_PARTY_REQUIRED')) {
      return const CloudFailure(
        'party_required',
        'Record a transfer only when you are its sender or recipient.',
      );
    }
    if (text.contains('TM_INVITATION_NOT_FOUND') ||
        text.contains('TM_INVITATION_EXPIRED')) {
      return const CloudFailure(
        'invitation_expired',
        'This invitation has expired or is no longer available to your email address.',
      );
    }
    if (text.contains('TM_ALREADY_MEMBER')) {
      return const CloudFailure(
        'already_member',
        'That account already belongs to this trip.',
      );
    }
    if (text.contains('TM_MEMBER_LIMIT') ||
        text.contains('TM_INVITATION_LIMIT')) {
      return const CloudFailure(
        'member_limit',
        'A trip supports up to 30 members and 30 pending invitations.',
      );
    }
    if (text.contains('TM_GROUP_REQUIRED')) {
      return const CloudFailure(
        'group_required',
        'Invitations are available for group trips.',
      );
    }
    if (text.contains('TM_INVALID_') ||
        error.code == '22023' ||
        error.code == '22P02' ||
        error.code == '23514') {
      return const CloudFailure(
        'validation',
        'Check the trip details, dates, amounts and selected members, then try again.',
      );
    }
    if (error.code == '42501') {
      return const CloudFailure(
        'permission',
        'Your account does not have permission to change this record.',
      );
    }
    return const CloudFailure(
      'server',
      'The server could not complete this change. Your unsynced edits are kept; try again.',
    );
  }
  return const CloudFailure(
    'network',
    'Could not reach TripMate. Your unsynced edits are kept on this device; check your connection and retry.',
  );
}
