import '../models/group.dart';

/// Net balance per member: positive = the others owe them, negative = they owe.
/// Same rule as the backend (`finance_backend.groups.balances`). Deleted rows are ignored.
Map<String, int> netBalances(Iterable<GroupExpense> expenses, Iterable<Settlement> settlements) {
  final net = <String, int>{};
  void add(String uid, int v) => net[uid] = (net[uid] ?? 0) + v;
  for (final e in expenses.where((e) => !e.deleted)) {
    add(e.paidBy, e.amount);
    e.split.forEach((uid, part) => add(uid, -part));
  }
  for (final s in settlements.where((s) => !s.deleted)) {
    add(s.from, s.amount);
    add(s.to, -s.amount);
  }
  return net;
}

/// Fewest-ish payments that settle everyone: repeatedly the biggest debtor pays the biggest
/// creditor. Never more than (members − 1) transfers. Ties are broken by uid so every device
/// shows the same plan.
List<Transfer> simplifyDebts(Map<String, int> net) {
  final debtors = [for (final e in net.entries) if (e.value < 0) [e.key, -e.value]];
  final creditors = [for (final e in net.entries) if (e.value > 0) [e.key, e.value]];
  int byAmount(List<Object> a, List<Object> b) {
    final c = (b[1] as int).compareTo(a[1] as int);
    return c != 0 ? c : (a[0] as String).compareTo(b[0] as String);
  }

  final out = <Transfer>[];
  while (debtors.isNotEmpty && creditors.isNotEmpty) {
    debtors.sort(byAmount);
    creditors.sort(byAmount);
    final d = debtors.first, c = creditors.first;
    final pay = (d[1] as int) < (c[1] as int) ? d[1] as int : c[1] as int;
    out.add(Transfer(d[0] as String, c[0] as String, pay));
    d[1] = (d[1] as int) - pay;
    c[1] = (c[1] as int) - pay;
    if (d[1] == 0) debtors.removeAt(0);
    if (c[1] == 0) creditors.removeAt(0);
  }
  return out;
}

/// The split the server will compute for an expense, shown live in the form before saving.
/// Returns null when the input is not valid yet (e.g. exact amounts don't add up).
Map<String, int>? previewSplit(int total, SplitMode mode, List<String> participants, Map<String, int> weights) {
  if (total <= 0 || participants.isEmpty) return null;
  switch (mode) {
    case SplitMode.equal:
      final base = total ~/ participants.length, rest = total % participants.length;
      return {for (final (i, uid) in participants.indexed) uid: base + (i < rest ? 1 : 0)};
    case SplitMode.exact:
      final parts = {for (final uid in participants) uid: weights[uid] ?? 0};
      if (parts.values.any((v) => v < 0) || parts.values.fold(0, (a, b) => a + b) != total) return null;
      return {for (final e in parts.entries) if (e.value > 0) e.key: e.value};
    case SplitMode.shares:
      final w = {for (final uid in participants) uid: weights[uid] ?? 1};
      if (w.values.any((v) => v < 1 || v > 1000)) return null;
      final sum = w.values.fold(0, (a, b) => a + b);
      final raw = {for (final uid in participants) uid: total * w[uid]! / sum};
      final out = {for (final uid in participants) uid: raw[uid]!.floor()};
      var left = total - out.values.fold(0, (a, b) => a + b);
      final order = [...participants]
        ..sort((a, b) {
          final c = (raw[b]! - out[b]!).compareTo(raw[a]! - out[a]!);
          return c != 0 ? c : participants.indexOf(a).compareTo(participants.indexOf(b));
        });
      for (final uid in order) {
        if (left == 0) break;
        out[uid] = out[uid]! + 1;
        left--;
      }
      return {for (final e in out.entries) if (e.value > 0) e.key: e.value};
  }
}
