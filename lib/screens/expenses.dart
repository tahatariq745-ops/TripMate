import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/material.dart';

import '../data/demo_store.dart';
import '../models/travel.dart';
import '../theme/app_theme.dart';
import '../utils/expense_math.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import 'transfers.dart';

const expenseCategories = [
  'Transport',
  'Food',
  'Accommodation',
  'Shopping',
  'Activities',
  'Other',
];
IconData expenseIcon(String category) => switch (category) {
  'Transport' => Icons.directions_car_outlined,
  'Food' => Icons.restaurant_rounded,
  'Accommodation' => Icons.hotel_outlined,
  'Shopping' => Icons.shopping_bag_outlined,
  'Activities' => Icons.hiking_rounded,
  _ => Icons.receipt_long_outlined,
};

class ExpenseScreen extends StatefulWidget {
  const ExpenseScreen({super.key, required this.store, required this.trip});
  final DemoStore store;
  final Trip trip;
  @override
  State<ExpenseScreen> createState() => _ExpenseScreenState();
}

class _ExpenseScreenState extends State<ExpenseScreen> {
  int tab = 0;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final t = widget.trip, s = widget.store;
      final personal = !t.group || tab == 1;
      final list =
          t.expenses
              .where(
                (e) => e.personal == personal && (!personal || e.payer == 'me'),
              )
              .toList()
            ..sort((a, b) => b.date.compareTo(a.date));
      final my = balances(t).where((b) => b.id == 'me').firstOrNull;
      final fraction = t.budget == 0
          ? 0.0
          : (t.budgetSpent / t.budget).clamp(0.0, 1.0).toDouble();
      return Scaffold(
        appBar: AppBar(
          title: const Text('Expenses'),
          actions: [
            IconButton(
              tooltip: 'Add expense',
              onPressed: () => openPage(
                context,
                ExpenseForm(store: s, trip: t, defaultPersonal: personal),
              ),
              icon: const Icon(Icons.add_circle_outline_rounded),
            ),
          ],
        ),
        body: PageBody(
          children: [
            PageIntro(
              t.group ? 'Group Expenses' : 'Personal Expenses',
              '${t.title} • ${t.group ? '${t.members.length} travellers' : 'Solo traveller'}',
            ),
            ForestBanner(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.account_balance_wallet_outlined,
                        color: Color(0xFFD8E9CF),
                        size: 22,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Trip Expense Summary',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 15),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _summary(
                          t.group ? 'Total shared spent' : 'Total spent',
                          money(t.budgetSpent),
                          Colors.white,
                        ),
                      ),
                      Container(width: 1, height: 43, color: Colors.white24),
                      const SizedBox(width: 13),
                      Expanded(
                        child: _summary(
                          t.group ? 'Your balance' : 'Budget left',
                          money(
                            t.group
                                ? (my?.net ?? 0)
                                : (t.budget - t.budgetSpent),
                          ),
                          (t.group
                                      ? (my?.net ?? 0)
                                      : (t.budget - t.budgetSpent)) <
                                  0
                              ? const Color(0xFFFFC6A4)
                              : const Color(0xFFD4F2CB),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  AnimatedProgress(
                    value: fraction,
                    minHeight: 5,
                    color: Palette.gold,
                    background: Colors.white24,
                  ),
                  const SizedBox(height: 7),
                  Text(
                    '${t.budgetSpent > t.budget ? 'Over budget by' : 'Remaining'} ${money((t.budget - t.budgetSpent).abs())}  •  Budget ${money(t.budget)}',
                    style: const TextStyle(
                      color: Color(0xFFD8E9CF),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            if (t.group) ...[
              const SizedBox(height: 12),
              Panel(
                padding: const EdgeInsets.all(11),
                child: Row(
                  children: [
                    Expanded(
                      child: _cost('My shared cost', money(my?.share ?? 0)),
                    ),
                    Expanded(child: _cost('Personal', money(t.personalSpent))),
                    Expanded(
                      child: _cost(
                        'My total',
                        money((my?.share ?? 0) + t.personalSpent),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 0, label: Text('Shared')),
                  ButtonSegment(value: 1, label: Text('Personal')),
                  ButtonSegment(value: 2, label: Text('Balances')),
                ],
                selected: {tab},
                showSelectedIcon: false,
                onSelectionChanged: (v) => setState(() => tab = v.first),
              ),
              const SizedBox(height: 4),
            ],
            if (t.group && tab == 2) ...[
              BalanceContent(store: s, trip: t),
            ] else ...[
              if (list.isNotEmpty) ...[
                const SizedBox(height: 8),
                ExpenseBreakdown(expenses: list),
              ],
              Padding(
                padding: const EdgeInsets.only(top: 13, bottom: 6),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 2,
                  children: [
                    Text(
                      personal ? 'My personal expenses' : 'Shared Expenses',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -.4,
                      ),
                    ),
                    TextButton(
                      onPressed: () => openPage(
                        context,
                        ExpenseForm(
                          store: s,
                          trip: t,
                          defaultPersonal: personal,
                        ),
                      ),
                      child: Text(
                        '+ Add expense',
                        style: TextStyle(
                          color: Palette.accent(context),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (list.isEmpty)
                const EmptyState(
                  Icons.receipt_long_outlined,
                  'No expenses yet',
                  'Add an expense to start tracking your travel spending.',
                ),
              for (final e in list) ...[
                Panel(
                  onTap: () => openPage(
                    context,
                    ExpenseForm(store: s, trip: t, expense: e),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 9,
                  ),
                  child: Row(
                    children: [
                      IconTile(expenseIcon(e.category), size: 36),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              e.title,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${shortDate(e.date)} • ${e.personal ? 'Only you' : 'Paid by ${t.memberName(e.payer, s.name)} · ${e.participants.length} people'}',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          money(e.amount),
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      const Icon(Icons.chevron_right, size: 16),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
              ],
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: () => openPage(
                  context,
                  ExpenseForm(store: s, trip: t, defaultPersonal: personal),
                ),
                icon: const Icon(Icons.add),
                label: const Text('Add expense'),
              ),
            ],
            if (t.group && tab == 0) ...[
              SectionTitle(
                'Split Balances',
                action: 'View all',
                onTap: () => setState(() => tab = 2),
              ),
              for (final b in balances(t)) ...[
                Panel(
                  onTap: () => setState(() => tab = 2),
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 16,
                        backgroundColor: Palette.pale,
                        foregroundColor: Palette.deep,
                        child: Text(
                          t
                              .memberName(b.id, s.name)
                              .characters
                              .first
                              .toUpperCase(),
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          t.memberName(b.id, s.name),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      Flexible(
                        child: Text(
                          b.net == 0
                              ? 'Settled'
                              : '${b.net < 0 ? 'Owes' : 'Gets'} ${money(b.net.abs())}',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: b.net < 0
                                ? Theme.of(context).colorScheme.error
                                : Palette.accent(context),
                          ),
                        ),
                      ),
                      const Icon(Icons.chevron_right, size: 16),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
              ],
            ],
            const SizedBox(height: 13),
            DemoNote(
              t.group
                  ? (s.isDemo
                        ? 'Personal expenses are separate from the shared budget and settlement balances. All changes are local to this demo.'
                        : 'Personal expenses are private to your account and do not change the shared budget or group balances.')
                  : 'Your expenses are personal. Group balances are hidden on solo trips.',
            ),
          ],
        ),
      );
    },
  );
  Widget _summary(String label, String value, Color color) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(color: Color(0xFFD8E9CF), fontSize: 12),
      ),
      const SizedBox(height: 5),
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 22,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    ],
  );
  Widget _cost(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 10)),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
        ),
      ],
    ),
  );
}

class BalanceContent extends StatelessWidget {
  const BalanceContent({super.key, required this.store, required this.trip});
  final DemoStore store;
  final Trip trip;
  @override
  Widget build(BuildContext context) {
    final values = balances(trip), transfers = settlements(values);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Member balances'),
        for (final b in values) ...[
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: Palette.pale,
                      foregroundColor: Palette.deep,
                      child: Text(
                        trip
                            .memberName(b.id, store.name)
                            .characters
                            .first
                            .toUpperCase(),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        trip.memberName(b.id, store.name),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    Pill(
                      b.net > 0
                          ? 'To receive'
                          : b.net < 0
                          ? 'To pay'
                          : 'Settled',
                      color: b.net < 0 ? const Color(0xFFFBE7E5) : Palette.pale,
                      foreground: b.net < 0 ? Palette.red : Palette.deep,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 16,
                  runSpacing: 5,
                  children: [
                    Text(
                      'Paid ${money(b.paid)}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    Text(
                      'Share ${money(b.share)}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  money(b.net.abs()),
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: b.net < 0
                        ? Theme.of(context).colorScheme.error
                        : Palette.accent(context),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
        const SectionTitle('Suggested settlements'),
        if (transfers.isEmpty)
          const EmptyState(
            Icons.check_circle_outline,
            'All settled',
            'No outstanding transfers between trip members.',
          ),
        for (final x in transfers) ...[
          InfoRow(
            icon: Icons.swap_horiz_rounded,
            title:
                '${trip.memberName(x.from, store.name)} → ${trip.memberName(x.to, store.name)}',
            subtitle: 'Suggested transfer only',
            trailing: Text(
              money(x.amount),
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: Palette.accent(context),
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 5),
        if (!store.isDemo && store.sync != null)
          TransferHistory(store: store, trip: trip)
        else
          const DemoNote(
            'These are calculated suggestions. TripMate does not send money or mark transfers as paid in this prototype.',
          ),
      ],
    );
  }
}

class ExpenseForm extends StatefulWidget {
  const ExpenseForm({
    super.key,
    required this.store,
    required this.trip,
    this.expense,
    this.defaultPersonal = false,
  });
  final DemoStore store;
  final Trip trip;
  final Expense? expense;
  final bool defaultPersonal;
  @override
  State<ExpenseForm> createState() => _ExpenseFormState();
}

class _ExpenseFormState extends State<ExpenseForm> {
  final key = GlobalKey<FormState>();
  late final TextEditingController title, amount;
  late bool personal;
  late String category, payer;
  late Set<String> participants;
  late DateTime date;
  @override
  void initState() {
    super.initState();
    final e = widget.expense;
    title = TextEditingController(text: e?.title ?? '');
    amount = TextEditingController(
      text: e == null ? '' : amountInput(e.amount),
    );
    personal = !widget.trip.group || (e?.personal ?? widget.defaultPersonal);
    category = e?.category ?? expenseCategories.first;
    payer = e?.payer ?? 'me';
    participants =
        e?.participants.toSet() ?? widget.trip.members.map((m) => m.id).toSet();
    date = e?.date ?? dayOnly(DateTime.now());
  }

  @override
  void dispose() {
    title.dispose();
    amount.dispose();
    super.dispose();
  }

  List<String> get splitIds {
    final allowed = widget.trip.members.map((m) => m.id).toSet();
    final previous = widget.expense?.participants ?? <String>[];
    return [
      ...previous.where(
        (id) => participants.contains(id) && allowed.contains(id),
      ),
      ...widget.trip.members
          .where((m) => participants.contains(m.id) && !previous.contains(m.id))
          .map((m) => m.id),
    ];
  }

  bool get locked =>
      widget.expense != null &&
      widget.trip.payments.any(
        (p) =>
            p.status == 'confirmed' &&
            p.expenseIds.contains(widget.expense!.id),
      );
  void save() {
    if (locked) {
      toast(
        context,
        'This expense is part of a confirmed transfer and cannot be changed.',
      );
      return;
    }
    if (!widget.store.isDemo && !widget.store.trips.contains(widget.trip)) {
      toast(context, 'This trip is no longer available.');
      return;
    }
    if (!key.currentState!.validate()) return;
    if (!personal && participants.isEmpty) {
      toast(context, 'Choose at least one participant.');
      return;
    }
    final e = Expense(
      id: widget.expense?.id ?? widget.store.id(),
      title: title.text.trim(),
      category: category,
      amount: parseMoney(amount.text)!,
      payer: personal ? 'me' : payer,
      participants: personal ? ['me'] : splitIds,
      date: date,
      personal: personal,
    );
    final i = widget.trip.expenses.indexWhere((x) => x.id == e.id);
    if (i < 0) {
      widget.trip.expenses.add(e);
    } else {
      widget.trip.expenses[i] = e;
    }
    widget.store.refresh();
    HapticFeedback.lightImpact();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    if (locked) {
      return Scaffold(
        appBar: AppBar(title: const Text('Recorded expense')),
        body: PageBody(
          children: [
            PageIntro(
              widget.expense!.title,
              'This expense is locked because a transfer covering it was confirmed.',
            ),
            Text(
              money(widget.expense!.amount),
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            Text(
              'Paid by ${widget.trip.memberName(widget.expense!.payer, widget.store.name)}',
            ),
            Text('Category: ${widget.expense!.category}'),
            Text(dateLabel(widget.expense!.date)),
            const SizedBox(height: 16),
            const Text(
              'You can add new expenses. Confirmed payment history stays unchanged.',
            ),
          ],
        ),
      );
    }
    if (!widget.trip.members.any((m) => m.id == payer)) payer = 'me';
    final n = parseMoney(amount.text);
    final preview = personal || participants.isEmpty || n == null
        ? null
        : Expense(
            id: 'preview',
            title: '',
            category: category,
            amount: n,
            payer: payer,
            participants: splitIds,
            date: date,
            personal: false,
          );
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.expense == null ? 'Add expense' : 'Edit expense'),
        actions: [
          if (widget.expense != null)
            IconButton(
              tooltip: 'Delete expense',
              icon: const Icon(Icons.delete_outline, color: Palette.red),
              onPressed: () async {
                if (await confirm(
                      context,
                      'Delete expense?',
                      'Member balances and totals will be recalculated.',
                    ) &&
                    context.mounted) {
                  final removed = widget.expense!;
                  final trip = widget.trip;
                  final store = widget.store;
                  final index = trip.expenses.indexWhere(
                    (e) => e.id == removed.id,
                  );
                  if (index < 0) return;
                  final messenger = ScaffoldMessenger.of(context);
                  trip.expenses.removeAt(index);
                  store.refresh();
                  Navigator.pop(context);
                  messenger.showSnackBar(
                    SnackBar(
                      content: const Text('Expense deleted'),
                      action: SnackBarAction(
                        label: 'Undo',
                        onPressed: () {
                          if (!trip.expenses.any((e) => e.id == removed.id) &&
                              store.trips.contains(trip)) {
                            trip.expenses.insert(
                              index.clamp(0, trip.expenses.length).toInt(),
                              removed,
                            );
                            store.refresh();
                          }
                        },
                      ),
                    ),
                  );
                }
              },
            ),
        ],
      ),
      body: Form(
        key: key,
        child: PageBody(
          children: [
            const PageIntro(
              'Keep track of spending',
              'Record what was paid and who should share the cost.',
            ),
            if (widget.trip.group) ...[
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                    value: false,
                    label: Text('Shared'),
                    icon: Icon(Icons.groups_outlined),
                  ),
                  ButtonSegment(
                    value: true,
                    label: Text('Personal'),
                    icon: Icon(Icons.person_outline),
                  ),
                ],
                selected: {personal},
                onSelectionChanged: (v) => setState(() => personal = v.first),
              ),
              const SizedBox(height: 16),
            ],
            TextFormField(
              controller: title,
              decoration: const InputDecoration(
                labelText: 'Expense name',
                hintText: 'e.g. Fuel, lunch',
              ),
              validator: requiredText,
              maxLength: 60,
            ),
            const SizedBox(height: 9),
            TextFormField(
              controller: amount,
              style: TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w800,
                color: Palette.accent(context),
              ),
              textAlign: TextAlign.center,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Amount (PKR)',
                prefixText: 'Rs. ',
              ),
              onChanged: (_) => setState(() {}),
              validator: (v) {
                final x = parseMoney(v ?? '');
                return x == null || x <= 0
                    ? 'Enter a positive amount with up to 2 decimals'
                    : null;
              },
            ),
            const SizedBox(height: 13),
            DropdownButtonFormField<String>(
              initialValue: category,
              decoration: const InputDecoration(labelText: 'Category'),
              items: expenseCategories
                  .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => category = v);
              },
            ),
            const SizedBox(height: 12),
            DateField(
              label: 'Expense date',
              value: date,
              onChanged: (d) => setState(() => date = d),
            ),
            if (!personal) ...[
              const SectionTitle('Who paid?'),
              DropdownButtonFormField<String>(
                initialValue: payer,
                decoration: const InputDecoration(labelText: 'Paid by'),
                items: widget.trip.members
                    .map(
                      (m) => DropdownMenuItem(
                        value: m.id,
                        child: Text(
                          widget.trip.memberName(m.id, widget.store.name),
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => payer = v);
                },
              ),
              SectionTitle(
                'Who shares this expense?',
                action: 'Select all',
                onTap: () => setState(
                  () => participants = widget.trip.members
                      .map((m) => m.id)
                      .toSet(),
                ),
              ),
              Panel(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Column(
                  children: [
                    for (final m in widget.trip.members)
                      CheckboxListTile(
                        controlAffinity: ListTileControlAffinity.leading,
                        activeColor: Palette.accent(context),
                        title: Text(
                          widget.trip.memberName(m.id, widget.store.name),
                        ),
                        value: participants.contains(m.id),
                        onChanged: (v) => setState(() {
                          if (v == true) {
                            participants.add(m.id);
                          } else {
                            participants.remove(m.id);
                          }
                        }),
                      ),
                  ],
                ),
              ),
              if (preview != null) ...[
                const SectionTitle('Split preview'),
                Panel(
                  child: Column(
                    children: [
                      for (final entry in expenseShares(preview).entries)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  widget.trip.memberName(
                                    entry.key,
                                    widget.store.name,
                                  ),
                                ),
                              ),
                              Text(
                                money(entry.value),
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ] else ...[
              const SizedBox(height: 16),
              const DemoNote(
                'Personal expenses are recorded for you only and do not change anyone else’s balance.',
              ),
            ],
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: save,
              icon: const Icon(Icons.check),
              label: const Text('Save expense'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Native, accessible breakdown of the expenses selected by the active tab.
class ExpenseBreakdown extends StatelessWidget {
  const ExpenseBreakdown({super.key, required this.expenses});
  final List<Expense> expenses;
  static const colors = [
    Color(0xFF236D5C),
    Color(0xFFD5A24D),
    Color(0xFF78946E),
    Color(0xFFA65F4D),
    Color(0xFF527A83),
    Color(0xFF928B77),
  ];
  @override
  Widget build(BuildContext context) {
    final amounts = [
      for (final category in expenseCategories)
        expenses
            .where((e) => e.category == category)
            .fold<int>(0, (sum, e) => sum + e.amount),
    ];
    final total = amounts.fold<int>(0, (sum, n) => sum + n);
    if (total <= 0) return const SizedBox.shrink();
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Spending breakdown',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
          ),
          const SizedBox(height: Gap.m),
          Row(
            children: [
              SizedBox(
                width: 108,
                height: 108,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned.fill(
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: 1),
                        duration: const Duration(milliseconds: 550),
                        builder: (context, value, _) => CustomPaint(
                          painter: _ExpenseRing(
                            amounts: amounts,
                            total: total,
                            progress: value,
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(19),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('Total', style: TextStyle(fontSize: 10)),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              money(total),
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  children: [
                    for (int i = 0; i < amounts.length; i++)
                      if (amounts[i] > 0)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Container(
                                width: 9,
                                height: 9,
                                decoration: BoxDecoration(
                                  color: colors[i],
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  expenseCategories[i],
                                  style: const TextStyle(fontSize: 11),
                                ),
                              ),
                              Text(
                                '${(100 * amounts[i] / total).round()}%',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Gap.s),
          Text(
            'Based on the selected expense list.',
            style: TextStyle(fontSize: 10, color: Palette.subtle(context)),
          ),
        ],
      ),
    );
  }
}

class _ExpenseRing extends CustomPainter {
  const _ExpenseRing({
    required this.amounts,
    required this.total,
    required this.progress,
  });
  final List<int> amounts;
  final int total;
  final double progress;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(9, 9, size.width - 18, size.height - 18);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 15;
    paint.color = const Color(0x3078946E);
    canvas.drawOval(rect, paint);
    double angle = -math.pi / 2;
    for (int i = 0; i < amounts.length; i++) {
      final span = 2 * math.pi * amounts[i] / total;
      if (span > 0) {
        paint.color = ExpenseBreakdown.colors[i];
        canvas.drawArc(rect, angle, span * progress, false, paint);
      }
      angle += span * progress;
    }
  }

  @override
  bool shouldRepaint(covariant _ExpenseRing oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.total != total ||
      oldDelegate.amounts.toString() != amounts.toString();
}
