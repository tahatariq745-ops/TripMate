import '../models/travel.dart';

// Equal split with deterministic remainder distribution in paisa.
Map<String, int> expenseShares(Expense expense) {
  final ids = expense.participants.toSet().toList();
  if (ids.isEmpty) return {};
  final base = expense.amount ~/ ids.length;
  final remainder = expense.amount % ids.length;
  return {
    for (var i = 0; i < ids.length; i++) ids[i]: base + (i < remainder ? 1 : 0),
  };
}

class MemberBalance {
  const MemberBalance(
    this.id,
    this.paid,
    this.share, [
    this.settlementAdjustment = 0,
  ]);
  final String id;
  final int paid, share;
  final int settlementAdjustment;
  int get net => paid - share + settlementAdjustment;
}

List<MemberBalance> balances(Trip trip) {
  final paid = <String, int>{for (final m in trip.members) m.id: 0};
  final share = Map<String, int>.of(paid);
  for (final expense in trip.expenses.where((e) => !e.personal)) {
    paid.update(
      expense.payer,
      (v) => v + expense.amount,
      ifAbsent: () => expense.amount,
    );
    for (final entry in expenseShares(expense).entries) {
      share.update(
        entry.key,
        (v) => v + entry.value,
        ifAbsent: () => entry.value,
      );
    }
  }
  final adjustments = <String, int>{};
  for (final payment in trip.payments.where((p) => p.status == 'confirmed')) {
    adjustments.update(
      payment.from,
      (v) => v + payment.amount,
      ifAbsent: () => payment.amount,
    );
    adjustments.update(
      payment.to,
      (v) => v - payment.amount,
      ifAbsent: () => -payment.amount,
    );
  }
  return {...paid.keys, ...share.keys, ...adjustments.keys}
      .map(
        (id) => MemberBalance(
          id,
          paid[id] ?? 0,
          share[id] ?? 0,
          adjustments[id] ?? 0,
        ),
      )
      .toList();
}

class Settlement {
  const Settlement(this.from, this.to, this.amount);
  final String from, to;
  final int amount;
}

// Calculate suggested transfers only. No payments are actually made.
List<Settlement> settlements(List<MemberBalance> values) {
  final creditors = values.where((b) => b.net > 0).toList();
  final debtors = values.where((b) => b.net < 0).toList();
  final remaining = {for (final b in values) b.id: b.net};
  final result = <Settlement>[];
  var c = 0, d = 0;
  while (c < creditors.length && d < debtors.length) {
    final to = creditors[c].id, from = debtors[d].id;
    final credit = remaining[to]!, debt = -remaining[from]!;
    final amount = credit < debt ? credit : debt;
    if (amount > 0) result.add(Settlement(from, to, amount));
    remaining[to] = credit - amount;
    remaining[from] = -debt + amount;
    if (remaining[to] == 0) c++;
    if (remaining[from] == 0) d++;
  }
  return result;
}
