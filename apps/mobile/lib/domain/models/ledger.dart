import 'package:vn_finance_parser/vn_finance_parser.dart';

import '../../utils/dates.dart';
import 'plans.dart';
import 'records.dart';

/// Income and expense totals of a set of transactions (transfers are neither).
class Totals {
  const Totals(this.income, this.expense);
  final int income;
  final int expense;
  int get net => income - expense;

  static Totals of(Iterable<Transaction> list) {
    var inc = 0, exp = 0;
    for (final t in list) {
      if (t.type == EntryType.income) inc += t.amount;
      if (t.type == EntryType.expense) exp += t.amount;
    }
    return Totals(inc, exp);
  }
}

/// Usage of one budget in a month.
class BudgetUsage {
  const BudgetUsage(this.budget, this.spent);
  final Budget budget;
  final int spent;
  double get percent => budget.limit > 0 ? spent / budget.limit * 100 : 0;
  BudgetLevel get level => percent >= 100
      ? BudgetLevel.over
      : percent >= 80
          ? BudgetLevel.warning
          : BudgetLevel.ok;
}

enum BudgetLevel { ok, warning, over }

/// Immutable snapshot of all synced records, with the read models the screens need.
/// Computed on read (NFR-032: a few thousand rows a year are cheap to scan).
class Ledger {
  Ledger({
    required List<Transaction> transactions,
    required List<Wallet> wallets,
    required List<Category> categories,
    required List<Budget> budgets,
    List<PlanRecord> plans = const [],
  })  : allPlans = plans,
        recurring = plans.whereType<Recurring>().where((r) => !r.deleted).toList()..sort((a, b) => a.startDate.compareTo(b.startDate)),
        debts = plans.whereType<Debt>().where((r) => !r.deleted).toList()..sort((a, b) => b.date.compareTo(a.date)),
        goals = plans.whereType<Goal>().where((r) => !r.deleted).toList(),
        allTransactions = transactions,
        allWallets = wallets,
        allCategories = categories,
        allBudgets = budgets,
        transactions = _sorted(transactions.where((t) => !t.deleted)),
        wallets = wallets.where((w) => !w.deleted).toList(),
        categories = categories.where((c) => !c.deleted).toList(),
        budgets = budgets.where((b) => !b.deleted).toList() {
    for (final w in allWallets) {
      _wallets[w.id] = w;
    }
    for (final c in allCategories) {
      _categories[c.id] = c;
    }
  }

  static final empty = Ledger(transactions: const [], wallets: const [], categories: const [], budgets: const []);

  /// Including soft-deleted rows (needed for sync and backup).
  final List<Transaction> allTransactions;
  final List<Wallet> allWallets;
  final List<Category> allCategories;
  final List<Budget> allBudgets;

  /// Recurring transactions, debts and goals (including soft-deleted rows).
  final List<PlanRecord> allPlans;
  final List<Recurring> recurring;
  final List<Debt> debts;
  final List<Goal> goals;
  PlanRecord? plan(String id) => allPlans.where((p) => p.id == id).firstOrNull;

  /// Live rows; transactions newest first.
  final List<Transaction> transactions;
  final List<Wallet> wallets;
  final List<Category> categories;
  final List<Budget> budgets;

  final _wallets = <String, Wallet>{};
  final _categories = <String, Category>{};
  final _balances = <String, int>{};
  final _monthCache = <String, List<Transaction>>{};

  static List<Transaction> _sorted(Iterable<Transaction> list) =>
      list.toList()..sort((a, b) => (b.date + b.createdAt).compareTo(a.date + a.createdAt));

  Wallet? wallet(String id) => _wallets[id];
  Category? category(String id) => _categories[id];
  Transaction? transaction(String id) => allTransactions.where((t) => t.id == id).firstOrNull;
  Budget? budget(String id) => allBudgets.where((b) => b.id == id).firstOrNull;

  List<Category> categoriesOf(EntryType type) => categories.where((c) => c.type == type).toList();

  /// Default wallet: the preference if it still exists, else Bank, else the first wallet.
  String defaultWallet(String? preferred) {
    if (preferred != null && wallets.any((w) => w.id == preferred)) return preferred;
    if (wallets.any((w) => w.id == 'w_bank')) return 'w_bank';
    return wallets.isEmpty ? '' : wallets.first.id;
  }

  /// Transactions of a month (`YYYY-MM`), newest first.
  List<Transaction> monthTx(String month) =>
      _monthCache.putIfAbsent(month, () => transactions.where((t) => t.date.startsWith(month)).toList());

  int walletBalance(String id) => _balances.putIfAbsent(id, () {
        var b = wallet(id)?.initial ?? 0;
        for (final t in transactions) {
          switch (t.type) {
            case EntryType.income when t.walletId == id:
              b += t.amount;
            case EntryType.expense when t.walletId == id:
              b -= t.amount;
            case EntryType.transfer:
              if (t.walletId == id) b -= t.amount;
              if (t.toWalletId == id) b += t.amount;
            default:
          }
        }
        return b;
      });

  int get totalBalance => wallets.fold(0, (s, w) => s + walletBalance(w.id));

  int spent(String categoryId, String month) => monthTx(month)
      .where((t) => t.type == EntryType.expense && t.categoryId == categoryId)
      .fold(0, (s, t) => s + t.amount);

  /// Amount per category of a month for [type], largest first.
  List<(String categoryId, int amount)> byCategory(String month, EntryType type) {
    final by = <String, int>{};
    for (final t in monthTx(month).where((t) => t.type == type)) {
      by[t.categoryId] = (by[t.categoryId] ?? 0) + t.amount;
    }
    return by.entries.map((e) => (e.key, e.value)).toList()..sort((a, b) => b.$2.compareTo(a.$2));
  }

  /// Budgets of a month, most used first.
  List<BudgetUsage> budgetUsage(String month) =>
      budgets.map((b) => BudgetUsage(b, spent(b.categoryId, month))).toList()
        ..sort((a, b) => b.percent.compareTo(a.percent));

  /// The category chosen last time for the same merchant / description (FR-012).
  String? learnedCategory(String note, EntryType type) {
    final key = merchantKey(note);
    if (key.isEmpty) return null;
    for (final t in transactions) {
      if (t.type == type && t.categoryId.isNotEmpty && merchantKey(t.note) == key) return t.categoryId;
    }
    return null;
  }

  /// Learned → keyword guess → "Other"; always a live category of [type] if one exists.
  String guessCategory(String note, EntryType type) {
    final id = learnedCategory(note, type) ??
        guessBankCategory(note, type) ??
        (type == EntryType.income ? 'c_other_income' : 'c_other_expense');
    final c = category(id);
    if (c != null && !c.deleted) return id;
    return categoriesOf(type).firstOrNull?.id ?? '';
  }

  /// Transactions repeated at least twice in the last 4 months (same type, category and
  /// merchant); the chip repeats the most recent one (FR-016).
  List<Transaction> frequent({int limit = 6, required String today}) {
    final since = '${shiftMonth(today.substring(0, 7), -4)}-01';
    final groups = <String, (Transaction, int)>{};
    for (final t in transactions) {
      if (t.isTransfer || t.date.compareTo(since) < 0) continue;
      final key = '${t.type.name}|${t.categoryId}|${merchantKey(t.note)}';
      final g = groups[key];
      groups[key] = g == null ? (t, 1) : (g.$1, g.$2 + 1);
    }
    final list = groups.values.where((g) => g.$2 >= 2).toList()..sort((a, b) => b.$2.compareTo(a.$2));
    return list.take(limit).map((g) => g.$1).toList();
  }

  /// Expense categories ordered by how often they are used.
  List<Category> topExpenseCategories({int limit = 8}) {
    final count = <String, int>{};
    for (final t in transactions.where((t) => t.type == EntryType.expense)) {
      count[t.categoryId] = (count[t.categoryId] ?? 0) + 1;
    }
    final cats = categoriesOf(EntryType.expense)..sort((a, b) => (count[b.id] ?? 0).compareTo(count[a.id] ?? 0));
    return cats.take(limit).toList();
  }

  /// Total expenses per month of a year (for the month picker).
  Map<String, int> expenseByMonth(int year) {
    final out = <String, int>{};
    for (final t in transactions) {
      if (t.type == EntryType.expense && t.date.startsWith('$year-')) {
        final m = t.date.substring(0, 7);
        out[m] = (out[m] ?? 0) + t.amount;
      }
    }
    return out;
  }

  int get pendingCount =>
      allTransactions.where((r) => r.dirty).length +
      allWallets.where((r) => r.dirty).length +
      allCategories.where((r) => r.dirty).length +
      allBudgets.where((r) => r.dirty).length;
}
