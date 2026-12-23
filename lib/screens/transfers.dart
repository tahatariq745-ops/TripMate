import 'package:flutter/material.dart';

import '../data/cloud_repository.dart';
import '../data/demo_store.dart';
import '../models/travel.dart';
import '../utils/expense_math.dart';
import '../utils/format.dart';
import '../widgets/common.dart';

class TransferHistory extends StatefulWidget {
  const TransferHistory({super.key, required this.store, required this.trip});
  final DemoStore store;
  final Trip trip;
  @override
  State<TransferHistory> createState() => _TransferHistoryState();
}

class _TransferHistoryState extends State<TransferHistory> {
  bool busy = false;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final s = widget.store, t = widget.trip;
      final suggestions = settlements(balances(t));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Record money that you have already sent or received outside TripMate. TripMate does not move money. The recipient confirms receipt before balances change.',
          ),
          const SizedBox(height: 12),
          for (final suggestion in suggestions.where(
            (x) => x.from == 'me' || x.to == 'me',
          )) ...[
            OutlinedButton.icon(
              onPressed: busy
                  ? null
                  : () => openPage(
                      context,
                      _TransferForm(store: s, trip: t, transfer: suggestion),
                    ),
              icon: const Icon(Icons.payments_outlined),
              label: Text(
                'Record ${money(suggestion.amount)} · ${t.memberName(suggestion.from, s.name)} → ${t.memberName(suggestion.to, s.name)}',
              ),
            ),
          ],
          const SectionTitle('Recorded transfers'),
          if (t.payments.isEmpty)
            const EmptyState(
              Icons.swap_horiz,
              'No transfers recorded',
              'After paying a friend, record it here so they can confirm receipt.',
            ),
          for (final payment in t.payments.reversed) ...[
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${t.memberName(payment.from, s.name)} → ${t.memberName(payment.to, s.name)}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text('${money(payment.amount)} · ${payment.status}'),
                  Text(
                    '${shortDate(payment.createdAt)} ${timeLabel(payment.createdAt)}',
                  ),
                  if (payment.notes.isNotEmpty) Text(payment.notes),
                  if (payment.status == 'pending' && payment.to == 'me') ...[
                    const SizedBox(height: 8),
                    FilledButton(
                      onPressed: busy ? null : () => change(payment, true),
                      child: const Text('Confirm money received'),
                    ),
                  ],
                  if (payment.status == 'pending' &&
                      (payment.from == 'me' || payment.to == 'me'))
                    TextButton(
                      onPressed: busy ? null : () => change(payment, false),
                      child: Text(
                        payment.from == 'me'
                            ? 'Cancel this record'
                            : 'Reject transfer record',
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
          const Text(
            'Expenses covered by a confirmed transfer are locked to preserve the agreed amounts. New expenses can still be added.',
            style: TextStyle(fontSize: 12),
          ),
        ],
      );
    },
  );
  Future<void> change(RecordedSettlement payment, bool confirmReceipt) async {
    if (!await confirm(
      context,
      confirmReceipt ? 'Confirm received?' : 'Cancel transfer record?',
      confirmReceipt
          ? 'Confirm only if you received ${money(payment.amount)}. This updates both balances and locks the expenses covered by this transfer.'
          : 'This pending record will be rejected. No balance will change.',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => busy = true);
    try {
      await widget.store.sync!.action(
        (r) => confirmReceipt
            ? r.confirmSettlement(settlementId: payment.id)
            : r.rejectSettlement(settlementId: payment.id),
      );
    } on CloudFailure catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}

class _TransferForm extends StatefulWidget {
  const _TransferForm({
    required this.store,
    required this.trip,
    required this.transfer,
  });
  final DemoStore store;
  final Trip trip;
  final Settlement transfer;
  @override
  State<_TransferForm> createState() => _TransferFormState();
}

class _TransferFormState extends State<_TransferForm> {
  final form = GlobalKey<FormState>();
  late final amount = TextEditingController(
    text: amountInput(widget.transfer.amount),
  );
  final notes = TextEditingController();
  late final requestId = widget.store.id();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    amount.dispose();
    notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Record a transfer')),
    body: Form(
      key: form,
      child: PageBody(
        children: [
          PageIntro(
            '${widget.trip.memberName(widget.transfer.from, widget.store.name)} → ${widget.trip.memberName(widget.transfer.to, widget.store.name)}',
            widget.transfer.to == 'me'
                ? 'You are confirming money you have already received.'
                : 'The recipient must confirm receipt before this changes balances.',
          ),
          TextFormField(
            controller: amount,
            enabled: !busy,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Amount (PKR)'),
            validator: (value) {
              final n = parseMoney(value ?? '');
              return n == null || n <= 0 || n > widget.transfer.amount
                  ? 'Use an amount up to ${money(widget.transfer.amount)}'
                  : null;
            },
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: notes,
            enabled: !busy,
            maxLength: 200,
            decoration: const InputDecoration(labelText: 'Note (optional)'),
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          FilledButton(
            onPressed: busy ? null : save,
            child: Text(
              busy
                  ? 'Saving…'
                  : widget.transfer.to == 'me'
                  ? 'Confirm receipt & save'
                  : 'Record sent transfer',
            ),
          ),
        ],
      ),
    ),
  );
  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    final sync = widget.store.sync!;
    String wire(String id) => id == 'me' ? sync.userId! : id;
    try {
      await sync.action((r) async {
        await r.recordSettlement(
          tripId: widget.trip.id,
          id: requestId,
          fromUserId: wire(widget.transfer.from),
          toUserId: wire(widget.transfer.to),
          amount: parseMoney(amount.text)!,
          notes: notes.text.trim(),
        );
      });
      if (mounted) Navigator.pop(context);
    } on CloudFailure catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}
