import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/travel.dart';
import 'cloud_repository.dart';
import 'demo_store.dart';
import 'travel_cache.dart';
import 'travel_codec.dart';

/// Account-scoped local drafts with optimistic concurrency on the server.
/// A revision mismatch never silently overwrites another traveller's work.
class TravelSyncController extends ChangeNotifier {
  TravelSyncController({
    required this.store,
    required this.repository,
    required this.cache,
    this.debounce = const Duration(milliseconds: 450),
    this.pollInterval = const Duration(seconds: 30),
  }) {
    store.addListener(_changed);
  }
  final DemoStore store;
  final TravelCloudRepository repository;
  final TravelCache cache;
  final Duration debounce;
  final Duration? pollInterval;
  String? _userId;
  int _generation = 0;
  bool _disposed = false, _applying = false;
  bool hydrating = false, syncing = false;
  CloudFailure? error;
  String? cacheError;
  DateTime? lastSynced;
  Future<void>? _running;
  Future<void> _cacheWork = Future.value();
  Timer? _timer, _poll;
  StreamSubscription<void>? _events;
  final Map<String, String> _sharedBase = {}, _privateBase = {};
  final Map<String, int> _deleted = {}, _known = {};
  final Map<String, Map<String, dynamic>> _remote = {};
  final Map<String, String> conflicts = {};
  final Map<String, List<Map<String, dynamic>>> activity = {},
      tripInvitations = {};
  List<Map<String, dynamic>> invitations = [];
  String? _preferencesBase;
  int _preferencesRevision = 0;
  Map<String, dynamic>? _remotePreferences;
  TravelCodec get _codec => TravelCodec(_userId!);
  bool get active => _userId != null && !store.isDemo;
  String? get userId => _userId;
  bool _valid(int generation) =>
      !_disposed && generation == _generation && active;
  String _hash(Object? value) => TravelCodec.fingerprint(value);
  Map<String, dynamic> get _preferences => {
    'favorites': store.favorites.toList()..sort(),
    'hiddenDestinations': store.hiddenDestinations.toList()..sort(),
    'darkMode': store.darkMode,
  };
  bool _sharedDirty(Trip t) => _sharedBase[t.id] != _hash(_codec.shared(t));
  bool _privateDirty(Trip t) =>
      _privateBase[t.id] != _hash(_codec.privateData(t));
  bool get hasPending =>
      active &&
      (_deleted.isNotEmpty ||
          store.trips.any((t) => _sharedDirty(t) || _privateDirty(t)) ||
          _preferencesBase != _hash(_preferences));
  int get pendingCount => !active
      ? 0
      : _deleted.length +
            store.trips
                .where((t) => _sharedDirty(t) || _privateDirty(t))
                .length +
            (_preferencesBase == _hash(_preferences) ? 0 : 1);
  String get status => hydrating
      ? 'Opening saved trips…'
      : cacheError != null
      ? 'Device storage needs attention'
      : conflicts.isNotEmpty
      ? 'Changes need your review'
      : syncing
      ? 'Syncing your trips…'
      : error?.code == 'setup_required'
      ? 'Database setup needed'
      : error != null
      ? 'Saved on device · sync paused'
      : hasPending
      ? 'Saved on device · waiting to sync'
      : 'All changes saved';

  Future<void> bindAccount(String? id, {bool erasePrevious = false}) async {
    if (_disposed || _userId == id) return;
    final previous = _userId;
    final generation = ++_generation;
    _timer?.cancel();
    _poll?.cancel();
    unawaited(_events?.cancel());
    _events = null;
    _userId = id;
    _running = null;
    syncing = false;
    error = null;
    cacheError = null;
    lastSynced = null;
    hydrating = id != null;
    _sharedBase.clear();
    _privateBase.clear();
    _deleted.clear();
    _known.clear();
    _remote.clear();
    conflicts.clear();
    activity.clear();
    tripInvitations.clear();
    invitations = [];
    _preferencesBase = null;
    _preferencesRevision = 0;
    _remotePreferences = null;
    if (erasePrevious && previous != null) {
      // Queue removal behind any outstanding write, preventing a late write
      // from restoring private data after explicit sign-out.
      _cacheWork = _cacheWork
          .then((_) => cache.remove(previous))
          .catchError((Object _) {});
    }
    _emit();
    if (id == null) return;
    try {
      await _cacheWork;
      if (!_valid(generation)) return;
      final saved = await cache.read(id);
      if (!_valid(generation)) return;
      if (saved != null) _restore(saved);
    } catch (_) {
      if (_valid(generation)) cacheError = 'Saved trips could not be opened on this device. Connect and retry.';
    } finally {
      if (_valid(generation)) {
        hydrating = false;
        _emit();
      }
    }
    if (!_valid(generation)) return;
    _events = repository.changes.listen(
      (_) => _schedule(),
      onError: (Object _) {},
    );
    if (pollInterval != null) {
      _poll = Timer.periodic(pollInterval!, (_) => unawaited(syncNow()));
    }
    await syncNow();
  }

  void _restore(Map<String, dynamic> saved) {
    if (saved['user_id'] != _userId || saved['version'] != 1) return;
    final restored = TravelCodec.objects(saved['trips'])
        .map(_codec.readTrip)
        .toList();
    _apply(() {
      store.trips
        ..clear()
        ..addAll(restored);
      _setPreferences(TravelCodec.object(saved['preferences']));
    });
    _sharedBase.addAll(
      TravelCodec.object(saved['shared_base'])
          .map((k, v) => MapEntry(k, v as String)),
    );
    _privateBase.addAll(
      TravelCodec.object(saved['private_base'])
          .map((k, v) => MapEntry(k, v as String)),
    );
    _deleted.addAll(
      TravelCodec.object(saved['deleted'])
          .map((k, v) => MapEntry(k, (v as num).toInt())),
    );
    _preferencesRevision = TravelCodec.integer(saved['preferences_revision']);
    _preferencesBase = saved['preferences_base'] as String?;
    conflicts.addAll(
      TravelCodec.object(saved['conflicts'])
          .map((k, v) => MapEntry(k, v as String)),
    );
    for (final trip in store.trips) {
      _known[trip.id] = trip.revision;
    }
  }

  void _setPreferences(Map<String, dynamic> p) {
    store.favorites
      ..clear()
      ..addAll((p['favorites'] as List? ?? []).cast<String>());
    store.hiddenDestinations
      ..clear()
      ..addAll((p['hiddenDestinations'] as List? ?? []).cast<String>());
    store.darkMode = p['darkMode'] == true;
  }

  void _apply(VoidCallback change) {
    _applying = true;
    try {
      change();
      store.refresh();
    } finally {
      _applying = false;
    }
  }

  void _emit() {
    if (_disposed) return;
    notifyListeners();
    _apply(() {});
  }

  void _changed() {
    if (_applying || !active || hydrating || store.accountId != _userId) return;
    final ids = store.trips.map((t) => t.id).toSet();
    for (final entry in _known.entries) {
      if (!ids.contains(entry.key) && entry.value > 0) {
        _deleted[entry.key] = entry.value;
      }
    }
    for (final trip in store.trips) {
      _known[trip.id] = trip.revision;
      _deleted.remove(trip.id); // Undo before the delete reaches the server.
    }
    _queueCache();
    _schedule();
    notifyListeners();
  }

  void _schedule() {
    if (!active || hydrating || _disposed) return;
    _timer?.cancel();
    _timer = Timer(debounce, () => unawaited(syncNow()));
  }

  void _queueCache() {
    if (!active || hydrating) return;
    final generation = _generation, id = _userId!;
    // Snapshot now; mutable model lists may change before disk I/O completes.
    final value = jsonDecode(
      jsonEncode({
        'version': 1,
        'user_id': id,
        'trips': store.trips.map(_codec.envelope).toList(),
        'preferences': _preferences,
        'preferences_revision': _preferencesRevision,
        'preferences_base': _preferencesBase,
        'shared_base': _sharedBase,
        'private_base': _privateBase,
        'deleted': _deleted,
        'conflicts': conflicts,
      }),
    ) as Map<String, dynamic>;
    _cacheWork = _cacheWork.then((_) async {
      if (generation != _generation) return;
      try {
        await cache.write(id, value);
        if (_valid(generation) && cacheError != null) {
          cacheError = null;
          _emit();
        }
      } catch (_) {
        if (_valid(generation)) {
          cacheError = 'This device could not save your changes. Keep TripMate open and retry before closing it.';
          _emit();
        }
      }
    });
  }

  Future<void> persistNow() async {
    _queueCache();
    await _cacheWork;
  }

  Future<void> syncNow() {
    if (!active || hydrating || _disposed) return Future.value();
    if (_running != null) return _running!;
    final generation = _generation;
    final work = _sync(generation);
    _running = work;
    return work.whenComplete(() {
      if (_generation == generation) {
        _running = null;
        if (!_disposed &&
            active &&
            hasPending &&
            error == null &&
            conflicts.isEmpty) {
          _schedule();
        }
      }
    });
  }

  Future<void> _sync(int generation) async {
    syncing = true;
    error = null;
    _emit();
    try {
      await _pull(generation);
      if (!_valid(generation)) return;
      await _push(generation);
      if (!_valid(generation)) return;
      await _pull(generation);
      if (!_valid(generation)) return;
      lastSynced = DateTime.now();
    } catch (e) {
      if (_valid(generation)) error = cloudFailure(e);
    } finally {
      if (_valid(generation)) {
        syncing = false;
        _queueCache();
        _emit();
      }
    }
  }

  Future<void> _pull(int generation) async {
    final snapshot = await repository.fetchSnapshot();
    if (!_valid(generation)) return;
    final envelopes = TravelCodec.objects(snapshot['trips']);
    final seen = <String>{};
    _apply(() {
      for (final envelope in envelopes) {
        final cloud = _codec.readTrip(envelope), id = cloud.id;
        seen.add(id);
        _remote[id] = envelope;
        activity[id] = TravelCodec.objects(envelope['activity']);
        tripInvitations[id] = TravelCodec.objects(envelope['invitations']);
        if (_deleted.containsKey(id)) {
          if (_deleted[id] != cloud.revision) {
            conflicts['$id:delete'] =
                'The trip changed before your deletion was synced.';
          }
          continue;
        }
        final local = store.trips.where((t) => t.id == id).firstOrNull;
        if (local == null) {
          store.trips.add(cloud);
          _sharedBase[id] = _hash(_codec.shared(cloud));
          _privateBase[id] = _hash(_codec.privateData(cloud));
          _known[id] = cloud.revision;
          continue;
        }
        final localShared = _codec.shared(local),
            localPrivate = _codec.privateData(local);
        final remoteShared = _codec.shared(cloud),
            remotePrivate = _codec.privateData(cloud);
        final sharedDirty = _sharedDirty(local),
            privateDirty = _privateDirty(local);
        final merged = Map<String, dynamic>.from(envelope);
        if (sharedDirty && _hash(localShared) != _hash(remoteShared)) {
          merged['document'] = localShared;
          merged['revision'] = local.revision;
          if (cloud.revision != local.revision) {
            conflicts['$id:shared'] =
                'The shared plan changed on another device.';
          }
        } else {
          _sharedBase[id] = _hash(remoteShared);
          conflicts.remove('$id:shared');
        }
        if (privateDirty && _hash(localPrivate) != _hash(remotePrivate)) {
          merged['private_document'] = localPrivate;
          merged['private_revision'] = local.privateRevision;
          if (cloud.privateRevision != local.privateRevision) {
            conflicts['$id:private'] =
                'Your private expenses or reminders changed on another device.';
          }
        } else {
          _privateBase[id] = _hash(remotePrivate);
          conflicts.remove('$id:private');
        }
        conflicts.remove('$id:access');
        TravelCodec.updateInPlace(local, _codec.readTrip(merged));
        _known[id] = local.revision;
      }
      for (final local in store.trips.toList()) {
        if (seen.contains(local.id) || local.revision == 0) continue;
        _remote.remove(local.id);
        activity.remove(local.id);
        tripInvitations.remove(local.id);
        if (_sharedDirty(local) || _privateDirty(local)) {
          conflicts['${local.id}:access'] = 'This trip was deleted or your membership ended. Your unsynced draft is kept here.';
        } else {
          store.trips.remove(local);
          _forget(local.id);
        }
      }
      for (final id in _deleted.keys.toList()) {
        if (!seen.contains(id)) _forget(id);
      }
      final prefs = TravelCodec.object(snapshot['preferences']);
      final document = TravelCodec.object(prefs['document']);
      final normalized = <String, dynamic>{
        'favorites': (document['favorites'] as List? ?? []).cast<String>()
          ..sort(),
        'hiddenDestinations':
            (document['hiddenDestinations'] as List? ?? []).cast<String>()
              ..sort(),
        'darkMode': document['darkMode'] == true,
      };
      final revision = TravelCodec.integer(prefs['revision']);
      _remotePreferences = {'document': normalized, 'revision': revision};
      // First connection without cached preferences adopts the server value.
      if (_preferencesBase == null &&
              _preferencesRevision == 0 &&
              store.favorites.isEmpty &&
              store.hiddenDestinations.isEmpty &&
              !store.darkMode ||
          _preferencesBase == _hash(_preferences) ||
          _hash(_preferences) == _hash(normalized)) {
        _setPreferences(normalized);
        _preferencesRevision = revision;
        _preferencesBase = _hash(normalized);
        conflicts.remove('preferences');
      } else if (revision != _preferencesRevision) {
        conflicts['preferences'] =
            'Your saved places or theme changed on another device.';
      }
      invitations = TravelCodec.objects(snapshot['invitations']);
    });
  }

  Future<void> _push(int generation) async {
    for (final entry in _deleted.entries.toList()) {
      if (!_valid(generation)) return;
      if (conflicts.keys.any((k) => k.startsWith('${entry.key}:'))) continue;
      try {
        await repository.deleteTrip(
          id: entry.key,
          expectedRevision: entry.value,
        );
        if (!_valid(generation)) return;
        _forget(entry.key);
      } on CloudFailure catch (e) {
        if (!_valid(generation)) return;
        if (e.code == 'conflict') {
          conflicts['${entry.key}:delete'] = e.message;
        } else {
          rethrow;
        }
      }
    }
    for (final trip in store.trips.toList()) {
      if (!_valid(generation)) return;
      if (!store.trips.contains(trip) ||
          conflicts.containsKey('${trip.id}:access')) {
        continue;
      }
      if (_sharedDirty(trip) && !conflicts.containsKey('${trip.id}:shared')) {
        final document = _codec.shared(trip);
        try {
          final result = await repository.saveTrip(
            id: trip.id,
            document: document,
            expectedRevision: trip.revision,
          );
          if (!_valid(generation)) return;
          trip.revision = TravelCodec.integer(result['revision']);
          trip.ownerId ??= _userId;
          _known[trip.id] = trip.revision;
          _sharedBase[trip.id] = _hash(document);
          if (!store.trips.contains(trip)) _deleted[trip.id] = trip.revision;
        } on CloudFailure catch (e) {
          if (!_valid(generation)) return;
          if (const {
            'conflict',
            'owner_required',
            'settled_expense_locked',
          }.contains(e.code)) {
            conflicts['${trip.id}:shared'] = e.message;
          } else if (e.code == 'not_member') {
            conflicts['${trip.id}:access'] = e.message;
          } else {
            rethrow;
          }
        }
      }
      if (!_valid(generation)) return;
      if (trip.revision > 0 &&
          _privateDirty(trip) &&
          !conflicts.containsKey('${trip.id}:private') &&
          !conflicts.containsKey('${trip.id}:access')) {
        final document = _codec.privateData(trip);
        try {
          final result = await repository.savePrivate(
            tripId: trip.id,
            document: document,
            expectedRevision: trip.privateRevision,
          );
          if (!_valid(generation)) return;
          trip.privateRevision = TravelCodec.integer(result['revision']);
          _privateBase[trip.id] = _hash(document);
        } on CloudFailure catch (e) {
          if (!_valid(generation)) return;
          if (e.code == 'conflict') {
            conflicts['${trip.id}:private'] = e.message;
          } else {
            rethrow;
          }
        }
      }
    }
    if (!_valid(generation)) return;
    if (_preferencesBase != _hash(_preferences) &&
        !conflicts.containsKey('preferences')) {
      final document = _preferences;
      try {
        final result = await repository.savePreferences(
          document: document,
          expectedRevision: _preferencesRevision,
        );
        if (!_valid(generation)) return;
        _preferencesRevision = TravelCodec.integer(result['revision']);
        _preferencesBase = _hash(document);
      } on CloudFailure catch (e) {
        if (!_valid(generation)) return;
        if (e.code == 'conflict') {
          conflicts['preferences'] = e.message;
        } else {
          rethrow;
        }
      }
    }
  }

  void _forget(String id) {
    _sharedBase.remove(id);
    _privateBase.remove(id);
    _known.remove(id);
    _deleted.remove(id);
    _remote.remove(id);
    conflicts.removeWhere((k, _) => k.startsWith('$id:'));
  }

  Map<String, dynamic>? remoteVersion(String id) => _remote[id];
  Map<String, dynamic>? get savedPreferences => _remotePreferences;
  Future<void> resolve(String key, {required bool keepLocal}) async {
    if (!active || !conflicts.containsKey(key)) return;
    if (key == 'preferences') {
      final latest = _remotePreferences;
      if (latest == null) return;
      _preferencesRevision = TravelCodec.integer(latest['revision']);
      _preferencesBase = _hash(latest['document']);
      if (!keepLocal) {
        _apply(() => _setPreferences(TravelCodec.object(latest['document'])));
      }
    } else {
      final split = key.lastIndexOf(':'),
          id = key.substring(0, key.lastIndexOf(':'));
      final part = key.substring(split + 1), envelope = _remote[id];
      final trip = store.trips.where((t) => t.id == id).firstOrNull;
      if (part == 'access') {
        if (keepLocal) return; // Revoked membership cannot be bypassed.
        _apply(() {
          if (trip != null) store.trips.remove(trip);
          _forget(id);
        });
      } else if (envelope != null) {
        final remote = _codec.readTrip(envelope);
        if (part == 'delete') {
          if (keepLocal) {
            _deleted[id] = remote.revision;
          } else {
            _deleted.remove(id);
            store.trips.add(remote);
            _sharedBase[id] = _hash(_codec.shared(remote));
            _privateBase[id] = _hash(_codec.privateData(remote));
            _known[id] = remote.revision;
          }
        } else if (trip != null) {
          final merged = _codec.envelope(trip);
          if (part == 'shared') {
            merged['revision'] = remote.revision;
            _sharedBase[id] = _hash(_codec.shared(remote));
            if (!keepLocal) merged['document'] = _codec.shared(remote);
          } else {
            merged['private_revision'] = remote.privateRevision;
            _privateBase[id] = _hash(_codec.privateData(remote));
            if (!keepLocal) {
              merged['private_document'] = _codec.privateData(remote);
            }
          }
          _apply(
            () => TravelCodec.updateInPlace(trip, _codec.readTrip(merged)),
          );
        }
      } else {
        return;
      }
    }
    conflicts.remove(key);
    _queueCache();
    _emit();
    await syncNow();
  }

  Future<void> action(
    Future<void> Function(TravelCloudRepository repo) operation,
  ) async {
    if (!active) {
      throw const CloudFailure('auth_required', 'Sign in to continue.');
    }
    final generation = _generation;
    await syncNow();
    if (!_valid(generation)) {
      throw const CloudFailure(
        'account_changed',
        'The signed-in account changed.',
      );
    }
    if (error != null) throw error!;
    if (hasPending || conflicts.isNotEmpty) {
      throw const CloudFailure(
        'conflict',
        'Sync and review your pending changes before managing invitations or transfers.',
      );
    }
    await operation(repository);
    if (!_valid(generation)) return;
    await syncNow();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _queueCache();
    _disposed = true;
    store.removeListener(_changed);
    _timer?.cancel();
    _poll?.cancel();
    unawaited(_events?.cancel());
    repository.dispose();
    super.dispose();
  }
}
