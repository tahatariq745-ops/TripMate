import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/cloud_repository.dart';
import '../data/demo_store.dart';
import '../data/travel_codec.dart';
import '../models/travel.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';

class CloudStatusCard extends StatelessWidget {
  const CloudStatusCard({super.key, required this.store});
  final DemoStore store;
  @override
  Widget build(BuildContext context) {
    final sync = store.sync;
    if (sync == null || store.isDemo) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: sync,
      builder: (context, _) => Panel(
        padding: const EdgeInsets.all(12),
        onTap: () => openPage(context, SyncStatusScreen(store: store)),
        child: Row(
          children: [
            Icon(
              sync.conflicts.isNotEmpty
                  ? Icons.sync_problem
                  : sync.error != null
                  ? Icons.cloud_off_outlined
                  : Icons.cloud_done_outlined,
              color: Palette.accent(context),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                sync.status,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (sync.syncing)
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              const Icon(Icons.chevron_right, size: 18),
          ],
        ),
      ),
    );
  }
}

class SyncStatusScreen extends StatelessWidget {
  const SyncStatusScreen({super.key, required this.store});
  final DemoStore store;
  @override
  Widget build(BuildContext context) {
    final sync = store.sync!;
    return ListenableBuilder(
      listenable: sync,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: const Text('Saved trips & sync')),
        body: PageBody(
          children: [
            PageIntro(
              sync.status,
              'Your account keeps trips and saved places across devices. Changes are also saved here while you are offline.',
            ),
            if (sync.lastSynced != null)
              Text(
                'Last checked: ${dateLabel(sync.lastSynced!)} · ${timeLabel(sync.lastSynced!)}',
              ),
            const SizedBox(height: 12),
            if (sync.cacheError != null) _Message(sync.cacheError!),
            if (sync.error != null) _Message(sync.error!.message),
            Text('${sync.pendingCount} records waiting to sync'),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: sync.syncing ? null : sync.syncNow,
              icon: const Icon(Icons.sync),
              label: Text(sync.syncing ? 'Syncing…' : 'Sync now'),
            ),
            for (final entry in sync.conflicts.entries.toList()) ...[
              const SizedBox(height: 14),
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _conflictTitle(entry.key),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    Text(entry.value),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: () => openPage(
                        context,
                        _ConflictReview(store: store, conflictKey: entry.key),
                      ),
                      child: const Text('Review changes'),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 22),
            const Text(
              'Shared plans refresh when the server reports a change and are checked periodically while the app is open. Private records are visible only to your account.',
            ),
          ],
        ),
      ),
    );
  }

  String _conflictTitle(String key) {
    if (key == 'preferences') return 'Saved places & appearance';
    final id = key.substring(0, key.lastIndexOf(':'));
    return store.trips.where((t) => t.id == id).firstOrNull?.title ??
        'Trip changes';
  }
}

class _ConflictReview extends StatefulWidget {
  const _ConflictReview({required this.store, required this.conflictKey});
  final DemoStore store;
  final String conflictKey;
  @override
  State<_ConflictReview> createState() => _ConflictReviewState();
}

class _ConflictReviewState extends State<_ConflictReview> {
  bool busy = false;
  @override
  Widget build(BuildContext context) {
    final sync = widget.store.sync!;
    final key = widget.conflictKey;
    final id = key == 'preferences'
        ? ''
        : key.substring(0, key.lastIndexOf(':'));
    final local = widget.store.trips.where((t) => t.id == id).firstOrNull;
    final remote = sync.remoteVersion(id);
    final codec = TravelCodec(sync.userId!);
    final cloud = remote == null ? null : codec.readTrip(remote);
    final accountPreferences = sync.savedPreferences;
    final canResolve =
        key.endsWith(':access') ||
        (key == 'preferences' ? accountPreferences != null : cloud != null);
    return Scaffold(
      appBar: AppBar(title: const Text('Review your changes')),
      body: PageBody(
        children: [
          Text(sync.conflicts[key] ?? 'This change has been resolved.'),
          const SizedBox(height: 14),
          if (local != null) _version(context, 'On this device', local),
          if (cloud != null) _version(context, 'Saved in your account', cloud),
          if (key == 'preferences') ...[
            _preferences('On this device', {
              'favorites': widget.store.favorites.toList(),
              'hiddenDestinations': widget.store.hiddenDestinations.toList(),
              'darkMode': widget.store.darkMode,
            }),
            if (accountPreferences != null)
              _preferences(
                'Saved in your account',
                TravelCodec.object(accountPreferences['document']),
              ),
          ],
          if (!canResolve)
            const Text(
              'Reconnect and sync to load the account version before resolving this change.',
            ),
          if (local != null)
            OutlinedButton.icon(
              onPressed: () async {
                await Clipboard.setData(
                  ClipboardData(
                    text: const JsonEncoder.withIndent('  ')
                        .convert(codec.envelope(local)),
                  ),
                );
                if (context.mounted) {
                  toast(
                    context,
                    'Your draft was copied. Keep it private if it contains personal expenses.',
                  );
                }
              },
              icon: const Icon(Icons.copy),
              label: const Text('Copy a backup of my draft'),
            ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: busy || !canResolve ? null : () => choose(false),
            child: Text(
              key.endsWith(':access')
                  ? 'Remove unavailable draft'
                  : 'Use account version',
            ),
          ),
          if (!key.endsWith(':access')) ...[
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: busy || !canResolve ? null : () => choose(true),
              child: Text(
                key.endsWith(':delete')
                    ? 'Delete the updated trip'
                    : 'Keep this device’s changes',
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _version(BuildContext context, String label, Trip t) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: Palette.accent(context),
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(t.title, style: Theme.of(context).textTheme.titleMedium),
          Text(
            '${t.destination.name} · ${shortDate(t.start)} – ${shortDate(t.end)}',
          ),
          Text(
            '${t.group ? 'Group' : 'Solo'} · ${t.purpose} · Budget ${money(t.budget)}',
          ),
          for (final a in t.activities)
            Text(
              '• ${dateLabel(a.date)} ${timeLabel(a.date)} · ${a.title}${a.done ? ' ✓' : ''}\n${a.place}${a.notes.isEmpty ? '' : '\n${a.notes}'}',
            ),
          for (final e in t.expenses)
            Text(
              '• ${e.personal ? 'Private' : 'Shared'}: ${e.title} · ${money(e.amount)}\n${dateLabel(e.date)} · ${e.category} · Paid by ${t.memberName(e.payer, widget.store.name)}\nShared by: ${e.participants.map((id) => t.memberName(id, widget.store.name)).join(', ')}',
            ),
          for (final task in t.tasks)
            Text(
              '• Packing: ${task.title}${task.done ? ' ✓' : ''} · ${t.memberName(task.assignee, widget.store.name)}',
            ),
          for (final r in t.reminders)
            Text(
              '• Reminder: ${r.title}${r.done ? ' ✓' : ''}\n${reminderLabel(r, t)}',
            ),
        ],
      ),
    ),
  );
  Widget _preferences(String label, Map<String, dynamic> values) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
          Text(
            'Saved places: ${(values['favorites'] as List? ?? []).join(', ')}',
          ),
          Text(
            'Hidden places: ${(values['hiddenDestinations'] as List? ?? []).join(', ')}',
          ),
          Text(
            values['darkMode'] == true ? 'Dark appearance' : 'Light appearance',
          ),
        ],
      ),
    ),
  );
  Future<void> choose(bool local) async {
    if (!await confirm(
      context,
      'Apply this version?',
      local
          ? 'This saves the reviewed device changes. Any newer account changes will be checked again before saving.'
          : 'This discards the conflicting changes on this device. Copy your draft first if you need to keep it.',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => busy = true);
    await widget.store.sync!.resolve(widget.conflictKey, keepLocal: local);
    if (mounted) Navigator.pop(context);
  }
}

class InvitationsScreen extends StatefulWidget {
  const InvitationsScreen({super.key, required this.store});
  final DemoStore store;
  @override
  State<InvitationsScreen> createState() => _InvitationsScreenState();
}

class _InvitationsScreenState extends State<InvitationsScreen> {
  bool busy = false;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store.sync!,
    builder: (context, _) {
      final sync = widget.store.sync!, items = sync.invitations;
      return Scaffold(
        appBar: AppBar(
          title: const Text('Trip invitations'),
          actions: [
            IconButton(
              tooltip: 'Refresh invitations',
              onPressed: busy ? null : sync.syncNow,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: PageBody(
          children: [
            const PageIntro(
              'Travel together',
              'Invitations sent to your account’s email appear here. Accept to share the trip plan, packing list and group expenses.',
            ),
            if (items.isEmpty)
              const EmptyState(
                Icons.mail_outline,
                'No invitations yet',
                'Ask the organizer to invite the email shown on your profile.',
              ),
            for (final item in items) ...[
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      TravelCodec.text(item['trip_title'], 'Trip invitation'),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'From ${TravelCodec.text(item['inviter_name'], 'the trip organizer')}',
                    ),
                    if (item['expires_at'] != null)
                      Text(
                        'Expires ${dateLabel(TravelCodec.date(item['expires_at']))}',
                      ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: busy
                          ? null
                          : () => act((r) async {
                              await r.acceptInvite(
                                inviteId: item['id'] as String,
                              );
                            }),
                      child: const Text('Accept invitation'),
                    ),
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => act(
                              (r) => r.declineInvite(
                                inviteId: item['id'] as String,
                              ),
                            ),
                      child: const Text('Decline'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (sync.error != null) _Message(sync.error!.message),
          ],
        ),
      );
    },
  );
  Future<void> act(
    Future<void> Function(TravelCloudRepository) operation,
  ) async {
    setState(() => busy = true);
    try {
      await widget.store.sync!.action(operation);
    } on CloudFailure catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}

class CloudMembersScreen extends StatefulWidget {
  const CloudMembersScreen({
    super.key,
    required this.store,
    required this.trip,
  });
  final DemoStore store;
  final Trip trip;
  @override
  State<CloudMembersScreen> createState() => _CloudMembersScreenState();
}

class _CloudMembersScreenState extends State<CloudMembersScreen> {
  final email = TextEditingController();
  bool busy = false;
  @override
  void dispose() {
    email.dispose();
    super.dispose();
  }

  Future<void> act(
    Future<void> Function(TravelCloudRepository) operation, {
    String? success,
  }) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await widget.store.sync!.action(operation);
      if (mounted && success != null) toast(context, success);
    } on CloudFailure catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final t = widget.trip, s = widget.store, sync = s.sync!;
      final organizer = t.myRole == 'owner';
      return Scaffold(
        appBar: AppBar(title: const Text('Travel companions')),
        body: PageBody(
          children: [
            PageIntro(
              t.title,
              '${t.members.length} confirmed members · ${organizer ? 'You organize this trip' : 'Shared with you'}',
            ),
            for (final m in t.members) ...[
              Panel(
                child: Row(
                  children: [
                    const Icon(Icons.person_outline),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t.memberName(m.id, s.name),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            m.role == 'owner' ? 'Organizer' : 'Member',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    if (organizer && m.id != 'me')
                      IconButton(
                        tooltip: 'Remove member',
                        onPressed: busy
                            ? null
                            : () async {
                                if (!await confirm(
                                  context,
                                  'Remove this member?',
                                  'They will lose access to this trip. Members referenced by expenses, transfers or packing assignments cannot be removed.',
                                )) {
                                  return;
                                }
                                await act(
                                  (r) => r.removeMember(
                                    tripId: t.id,
                                    userId: m.id,
                                  ),
                                );
                              },
                        icon: const Icon(Icons.person_remove_outlined),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
            if (organizer) ...[
              const SectionTitle('Invite a friend'),
              TextField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'Their TripMate email',
                  prefixIcon: Icon(Icons.mail_outline),
                ),
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: busy
                    ? null
                    : () async {
                        final address = email.text.trim().toLowerCase();
                        if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                            .hasMatch(address)) {
                          toast(context, 'Enter a valid email address.');
                          return;
                        }
                        await act(
                          (r) async {
                            await r.invite(tripId: t.id, email: address);
                          },
                          success: 'Invitation saved. Your friend can accept it in TripMate.',
                        );
                      },
                icon: const Icon(Icons.person_add_alt),
                label: Text(busy ? 'Please wait…' : 'Invite to trip'),
              ),
              const SizedBox(height: 8),
              const Text(
                'Invitations appear inside TripMate. Your friend should sign in with this email and open Trip invitations. No invitation email is sent.',
                style: TextStyle(fontSize: 12),
              ),
              for (final invitation
                  in sync.tripInvitations[t.id] ??
                      <Map<String, dynamic>>[]) ...[
                const SizedBox(height: 8),
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(TravelCodec.text(invitation['email'])),
                      Text(TravelCodec.text(invitation['status'], 'pending')),
                      if (invitation['status'] == 'pending')
                        TextButton(
                          onPressed: busy
                              ? null
                              : () => act(
                                  (r) => r.revokeInvite(
                                    inviteId: invitation['id'] as String,
                                  ),
                                ),
                          child: const Text('Cancel invitation'),
                        ),
                    ],
                  ),
                ),
              ],
            ],
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () =>
                  openPage(context, TripActivityScreen(store: s, trip: t)),
              icon: const Icon(Icons.history),
              label: const Text('Trip activity'),
            ),
          ],
        ),
      );
    },
  );
}

class TripActivityScreen extends StatelessWidget {
  const TripActivityScreen({
    super.key,
    required this.store,
    required this.trip,
  });
  final DemoStore store;
  final Trip trip;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store.sync!,
    builder: (context, _) {
      final entries = store.sync!.activity[trip.id] ?? <Map<String, dynamic>>[];
      return Scaffold(
        appBar: AppBar(title: const Text('Trip activity')),
        body: PageBody(
          children: [
            const PageIntro(
              'Recent activity',
              'The most recent 50 shared changes recorded by the server. Private expenses and reminders are excluded.',
            ),
            if (entries.isEmpty)
              const EmptyState(
                Icons.history,
                'No activity yet',
                'Sync this trip to see its recorded changes.',
              ),
            for (final e in entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: InfoRow(
                  icon: Icons.history,
                  title: _event(TravelCodec.text(e['event'])),
                  subtitle:
                      '${trip.memberName(e['actor_id'] == store.accountId ? 'me' : TravelCodec.text(e['actor_id']), store.name)} · ${e['created_at'] == null ? '' : '${shortDate(TravelCodec.date(e['created_at']))} ${timeLabel(TravelCodec.date(e['created_at']))}'}',
                ),
              ),
          ],
        ),
      );
    },
  );
  String _event(String action) =>
      const {
        'trip_created': 'Trip created',
        'trip_updated': 'Shared trip updated',
        'member_invited': 'A friend was invited',
        'invitation_accepted': 'A member joined',
        'invitation_revoked': 'Invitation cancelled',
        'member_removed': 'Member removed',
        'settlement_recorded': 'Transfer recorded',
        'settlement_confirmed': 'Transfer confirmed',
        'settlement_rejected': 'Transfer rejected',
      }[action] ??
      action.replaceAll('_', ' ');
}

class _Message extends StatelessWidget {
  const _Message(this.message);
  final String message;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Text(
      message,
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );
}
