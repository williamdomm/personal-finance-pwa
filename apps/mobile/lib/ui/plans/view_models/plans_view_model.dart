import 'package:vn_finance_parser/vn_finance_parser.dart';

import '../../../data/repositories/inbox_repository.dart';
import '../../../data/repositories/ledger_repository.dart';
import '../../../data/repositories/settings_repository.dart';
import '../../../domain/models/ledger.dart';
import '../../../domain/models/plans.dart';
import '../../../utils/dates.dart';
import '../../core/view_model.dart';

/// Recurring transactions, debts and savings goals (FR-110–FR-112).
class PlansViewModel extends DerivedViewModel {
  PlansViewModel(this._ledger, this._settings, this._inbox) : super([_ledger, _settings]);

  final LedgerRepository _ledger;
  final SettingsRepository _settings;
  final InboxRepository _inbox;

  Ledger get ledger => _ledger.ledger;
  String get today => todayIso();
  String get defaultWallet => ledger.defaultWallet(_settings.defaultWallet);

  /* ---------- Recurring ---------- */
  List<Recurring> get recurring => ledger.recurring;

  /// Monthly equivalent of all recurring expenses (weekly × 52 / 12, yearly / 12).
  int get monthlyRecurringExpense => recurring.where((r) => r.type == EntryType.expense).fold(
      0,
      (s, r) => s +
          switch (r.freq) {
            Freq.weekly => (r.amount * 52 / 12).round(),
            Freq.monthly => r.amount,
            Freq.yearly => (r.amount / 12).round(),
          });

  /// Saves, then creates whatever is already due (e.g. a start date in the past).
  Future<Recurring> saveRecurring(Recurring r) async {
    final saved = await _ledger.savePlan(r);
    await _inbox.runRecurring();
    return saved;
  }

  /* ---------- Debts ---------- */
  List<Debt> get openDebts => ledger.debts.where((d) => !d.settled).toList();
  List<Debt> get settledDebts => ledger.debts.where((d) => d.settled).toList();
  int get owedToMe => openDebts.where((d) => d.kind == DebtKind.lent).fold(0, (s, d) => s + d.left);
  int get iOwe => openDebts.where((d) => d.kind == DebtKind.borrowed).fold(0, (s, d) => s + d.left);

  /// People seen before, most recent first (one-tap pick in the form).
  List<String> get people {
    final out = <String>[];
    for (final d in ledger.debts) {
      if (d.person.isNotEmpty && !out.contains(d.person)) out.add(d.person);
    }
    return out.take(8).toList();
  }

  Future<Debt> saveDebt(Debt d) => _ledger.savePlan(d);

  Future<Debt> addPayment(Debt d, int amount, {String? date}) =>
      _ledger.savePlan(d.copyWith(payments: [...d.payments, Entry(date ?? today, amount)]));

  /* ---------- Goals ---------- */
  List<Goal> get goals => ledger.goals;
  int get totalSaved => goals.fold(0, (s, g) => s + g.saved);

  Future<Goal> saveGoal(Goal g) => _ledger.savePlan(g);

  /// [amount] < 0 = take money out of the goal.
  Future<Goal> deposit(Goal g, int amount) => _ledger.savePlan(g.copyWith(deposits: [...g.deposits, Entry(today, amount)]));

  /* ---------- Common ---------- */
  Future<void> delete(String id) => _ledger.deletePlan(id);

  /// Undo for a delete or an edit: puts [previous] back.
  Future<void> restore(PlanRecord previous) => _ledger.savePlan(withSyncState(previous, deleted: false));
}
