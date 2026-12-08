import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:vn_finance_parser/vn_finance_parser.dart';

import '../../domain/models/ledger.dart';
import '../../domain/models/plans.dart';
import '../../domain/models/records.dart';
import '../../domain/models/seed.dart';
import '../services/database/app_database.dart';

/// Single source of truth for the synced records (transactions, wallets, categories,
/// budgets). Local-first: every write goes to SQLite, is flagged dirty and notifies
/// listeners; [SyncRepository] pushes dirty rows later (FR-081, NFR-001).
class LedgerRepository extends ChangeNotifier {
  LedgerRepository(this._db);

  final AppDatabase _db;
  Ledger _ledger = Ledger.empty;
  bool _loaded = false;
  final _rand = Random();

  Ledger get ledger => _ledger;
  bool get loaded => _loaded;

  /// Loads everything into memory and seeds default categories / wallets on first launch.
  Future<void> load() async {
    if (await _db.getMeta('seeded') == null) {
      await _db.batch((b) {
        b.insertAllOnConflictUpdate(_db.categories, seedCategoryRecords().map(_categoryRow));
        b.insertAllOnConflictUpdate(_db.wallets, seedWalletRecords().map(_walletRow));
      });
      await _db.setMeta('seeded', '1');
    }
    await _reload();
    await _migrateTransportIcon();
    _loaded = true;
    notifyListeners();
  }

  /// The Transport seed icon changed from a motorbike to a car. Devices that still show the
  /// old default get the new one once (synced like any edit); a custom icon is left alone.
  Future<void> _migrateTransportIcon() async {
    if (await _db.getMeta('transportCar') != null) return;
    final c = _ledger.category('c_transport');
    if (c != null && !c.deleted && c.icon == '🛵') await saveCategory(c.copyWith(icon: '🚗'));
    await _db.setMeta('transportCar', '1');
  }

  Future<void> _reload() async {
    _ledger = Ledger(
      transactions: (await _db.select(_db.transactions).get()).map(_tx).toList(),
      wallets: (await _db.select(_db.wallets).get()).map(_wallet).toList(),
      categories: (await _db.select(_db.categories).get()).map(_category).toList(),
      budgets: (await _db.select(_db.budgets).get()).map(_budget).toList(),
      plans: (await _db.select(_db.planRows).get()).map(_plan).toList(),
    );
  }

  Future<void> _commit() async {
    await _reload();
    notifyListeners();
  }

  /// New id in the v1 style: prefix + base36 time + random (server accepts `^[A-Za-z][\w-]{2,60}$`).
  String newId(String prefix) =>
      '$prefix${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}${_rand.nextInt(1 << 30).toRadixString(36).padLeft(5, '0').substring(0, 5)}';

  /// Strictly increasing edit time, so an edit always wins over the previous version.
  int _nextUpdatedAt(int? previous) => max(DateTime.now().millisecondsSinceEpoch, (previous ?? 0) + 1);

  /* ---------------- Transactions ---------------- */

  /// Inserts or updates; returns the stored record.
  Future<Transaction> saveTransaction(Transaction t) async => (await saveTransactions([t])).single;

  Future<List<Transaction>> saveTransactions(List<Transaction> list) async {
    final out = <Transaction>[];
    await _db.batch((b) {
      for (final t in list) {
        final id = t.id.isEmpty ? newId('t') : t.id;
        final old = _ledger.transaction(id);
        final rec = t.copyWith(id: id, updatedAt: _nextUpdatedAt(old?.updatedAt), dirty: true);
        b.insert(_db.transactions, _txRow(rec), mode: InsertMode.insertOrReplace);
        out.add(rec);
      }
    });
    await _commit();
    return out;
  }

  Future<void> deleteTransactions(Iterable<String> ids) async {
    final list = [for (final id in ids) _ledger.transaction(id)?.copyWith(deleted: true)].nonNulls.toList();
    if (list.isNotEmpty) await saveTransactions(list);
  }

  /* ---------------- Wallets, categories, budgets ---------------- */

  Future<Wallet> saveWallet(Wallet w) async {
    final id = w.id.isEmpty ? newId('w') : w.id;
    final rec = w.copyWith(id: id, updatedAt: _nextUpdatedAt(_ledger.wallet(id)?.updatedAt), dirty: true);
    await _db.into(_db.wallets).insertOnConflictUpdate(_walletRow(rec));
    await _commit();
    return rec;
  }

  Future<void> deleteWallet(String id) async {
    final w = _ledger.wallet(id);
    if (w != null) await saveWallet(w.copyWith(deleted: true));
  }

  Future<Category> saveCategory(Category c) async {
    final id = c.id.isEmpty ? newId('c') : c.id;
    final rec = c.copyWith(id: id, updatedAt: _nextUpdatedAt(_ledger.category(id)?.updatedAt), dirty: true);
    await _db.into(_db.categories).insertOnConflictUpdate(_categoryRow(rec));
    // An income category cannot have a budget.
    if (rec.type == EntryType.income || rec.deleted) {
      for (final b in _ledger.budgets.where((b) => b.categoryId == id)) {
        await _saveBudgetRow(b.copyWith(deleted: true));
      }
    }
    await _commit();
    return rec;
  }

  Future<void> deleteCategory(String id) async {
    final c = _ledger.category(id);
    if (c != null) await saveCategory(c.copyWith(deleted: true));
  }

  Future<void> _saveBudgetRow(Budget b) async {
    final id = b.id.isEmpty ? newId('b') : b.id;
    final rec = b.copyWith(id: id, updatedAt: _nextUpdatedAt(_ledger.budget(id)?.updatedAt), dirty: true);
    await _db.into(_db.budgets).insertOnConflictUpdate(_budgetRow(rec));
  }

  Future<void> saveBudget(Budget b) async {
    await _saveBudgetRow(b);
    await _commit();
  }

  Future<void> deleteBudget(String id) async {
    final b = _ledger.budget(id);
    if (b != null) await saveBudget(b.copyWith(deleted: true));
  }

  /* ---------------- Recurring, debts, goals ---------------- */

  /// Inserts or updates a recurring transaction, debt or goal (new id if empty).
  Future<T> savePlan<T extends PlanRecord>(T r) async {
    final prefix = switch (r) { Recurring _ => 'rc', Debt _ => 'd', _ => 'g' };
    final id = r.id.isEmpty ? newId(prefix) : r.id;
    final rec = withSyncState(r, id: id, updatedAt: _nextUpdatedAt(_ledger.plan(id)?.updatedAt), dirty: true) as T;
    await _db.into(_db.planRows).insertOnConflictUpdate(_planRow(rec));
    await _commit();
    return rec;
  }

  Future<void> deletePlan(String id) async {
    final r = _ledger.plan(id);
    if (r != null) await savePlan(withSyncState(r, deleted: true));
  }

  /* ---------------- Sync support ---------------- */

  /// Dirty rows per table in the sync format.
  Map<String, List<Map<String, Object?>>> dirtyChanges() => {
        'transactions': [for (final r in _ledger.allTransactions.where((r) => r.dirty)) r.toSyncJson()],
        'wallets': [for (final r in _ledger.allWallets.where((r) => r.dirty)) r.toSyncJson()],
        'categories': [for (final r in _ledger.allCategories.where((r) => r.dirty)) r.toSyncJson()],
        'budgets': [for (final r in _ledger.allBudgets.where((r) => r.dirty)) r.toSyncJson()],
        for (final t in planTables) t: [for (final r in _ledger.allPlans.where((r) => r.dirty && tableOf(r) == t)) r.toSyncJson()],
      };

  /// After a successful push: rows not edited since they were sent are clean again.
  /// Then merges rows from the server: a newer local dirty row wins (pushed next time).
  /// Returns how many rows changed locally.
  Future<int> applySyncResult(Map<String, List<Map<String, Object?>>> sent, Map<String, Object?> received) async {
    var changed = 0;
    final sentAt = {
      for (final e in sent.entries)
        for (final r in e.value) '${e.key}:${r['id']}': r['updatedAt'],
    };
    bool stillAsSent(String table, String id, int updatedAt) => sentAt['$table:$id'] == updatedAt;

    List<Map<String, Object?>> rows(String table) =>
        ((received[table] as List?) ?? const []).whereType<Map>().map((m) => m.cast<String, Object?>()).toList();

    await _db.transaction(() async {
      // 1) Clear dirty flags of what the server accepted.
      for (final t in _ledger.allTransactions.where((r) => r.dirty && stillAsSent('transactions', r.id, r.updatedAt))) {
        await _db.into(_db.transactions).insertOnConflictUpdate(_txRow(t.copyWith(dirty: false)));
      }
      for (final w in _ledger.allWallets.where((r) => r.dirty && stillAsSent('wallets', r.id, r.updatedAt))) {
        await _db.into(_db.wallets).insertOnConflictUpdate(_walletRow(w.copyWith(dirty: false)));
      }
      for (final c in _ledger.allCategories.where((r) => r.dirty && stillAsSent('categories', r.id, r.updatedAt))) {
        await _db.into(_db.categories).insertOnConflictUpdate(_categoryRow(c.copyWith(dirty: false)));
      }
      for (final b in _ledger.allBudgets.where((r) => r.dirty && stillAsSent('budgets', r.id, r.updatedAt))) {
        await _db.into(_db.budgets).insertOnConflictUpdate(_budgetRow(b.copyWith(dirty: false)));
      }
      for (final r in _ledger.allPlans.where((r) => r.dirty && stillAsSent(tableOf(r), r.id, r.updatedAt))) {
        await _db.into(_db.planRows).insertOnConflictUpdate(_planRow(withSyncState(r, dirty: false)));
      }
      await _reload();

      // 2) Merge incoming rows (last write wins).
      bool keepLocal(({bool dirty, int updatedAt})? local, int incoming) =>
          local != null && local.dirty && local.updatedAt > incoming;

      for (final j in rows('transactions')) {
        final inc = Transaction.fromSyncJson(j);
        final loc = _ledger.transaction(inc.id);
        if (keepLocal(loc == null ? null : (dirty: loc.dirty, updatedAt: loc.updatedAt), inc.updatedAt)) continue;
        if (loc?.updatedAt != inc.updatedAt) changed++;
        await _db.into(_db.transactions).insertOnConflictUpdate(_txRow(inc));
      }
      for (final j in rows('wallets')) {
        final inc = Wallet.fromSyncJson(j);
        final loc = _ledger.wallet(inc.id);
        if (keepLocal(loc == null ? null : (dirty: loc.dirty, updatedAt: loc.updatedAt), inc.updatedAt)) continue;
        if (loc?.updatedAt != inc.updatedAt) changed++;
        await _db.into(_db.wallets).insertOnConflictUpdate(_walletRow(inc));
      }
      for (final j in rows('categories')) {
        final inc = Category.fromSyncJson(j);
        final loc = _ledger.category(inc.id);
        if (keepLocal(loc == null ? null : (dirty: loc.dirty, updatedAt: loc.updatedAt), inc.updatedAt)) continue;
        if (loc?.updatedAt != inc.updatedAt) changed++;
        await _db.into(_db.categories).insertOnConflictUpdate(_categoryRow(inc));
      }
      for (final j in rows('budgets')) {
        final inc = Budget.fromSyncJson(j);
        final loc = _ledger.budget(inc.id);
        if (keepLocal(loc == null ? null : (dirty: loc.dirty, updatedAt: loc.updatedAt), inc.updatedAt)) continue;
        if (loc?.updatedAt != inc.updatedAt) changed++;
        await _db.into(_db.budgets).insertOnConflictUpdate(_budgetRow(inc));
      }
      for (final t in planTables) {
        for (final j in rows(t)) {
          final inc = parsePlan(t, j);
          if (inc.id.isEmpty) continue;
          final loc = _ledger.plan(inc.id);
          if (keepLocal(loc == null ? null : (dirty: loc.dirty, updatedAt: loc.updatedAt), inc.updatedAt)) continue;
          if (loc?.updatedAt != inc.updatedAt) changed++;
          await _db.into(_db.planRows).insertOnConflictUpdate(_planRow(inc));
        }
      }
    });
    await _commit();
    return changed;
  }

  /// Removes every transaction, wallet, category and budget from this device and restores the
  /// default categories and wallets (sign-out without keeping data). Cloud data is untouched.
  Future<void> wipe() async {
    await _db.transaction(() async {
      await _db.delete(_db.transactions).go();
      await _db.delete(_db.wallets).go();
      await _db.delete(_db.categories).go();
      await _db.delete(_db.budgets).go();
      await _db.delete(_db.planRows).go();
      await _db.batch((b) {
        b.insertAllOnConflictUpdate(_db.categories, seedCategoryRecords().map(_categoryRow));
        b.insertAllOnConflictUpdate(_db.wallets, seedWalletRecords().map(_walletRow));
      });
    });
    await _commit();
  }

  /// Marks every row dirty (the first sync of an account uploads everything on the device).
  Future<void> markAllDirty() async {
    await _db.transaction(() async {
      await _db.update(_db.transactions).write(const TransactionsCompanion(dirty: Value(true)));
      await _db.update(_db.wallets).write(const WalletsCompanion(dirty: Value(true)));
      await _db.update(_db.categories).write(const CategoriesCompanion(dirty: Value(true)));
      await _db.update(_db.budgets).write(const BudgetsCompanion(dirty: Value(true)));
      await _db.update(_db.planRows).write(const PlanRowsCompanion(dirty: Value(true)));
    });
    await _commit();
  }

  /* ---------------- Backup (FR-084) ---------------- */

  /// Backup in the v1 JSON format (importable by v1 and v2).
  Map<String, Object?> exportBackup() => {
        'app': 'personal-finance',
        'version': 1,
        'exportedAt': DateTime.now().toUtc().toIso8601String(),
        ...allRecords(),
      };

  /// Every row (including tombstones) in the sync format.
  Map<String, List<Map<String, Object?>>> allRecords() => {
        'transactions': [for (final r in _ledger.allTransactions) r.toSyncJson()],
        'wallets': [for (final r in _ledger.allWallets) r.toSyncJson()],
        'categories': [for (final r in _ledger.allCategories) r.toSyncJson()],
        'budgets': [for (final r in _ledger.allBudgets) r.toSyncJson()],
        for (final t in planTables) t: [for (final r in _ledger.allPlans.where((r) => tableOf(r) == t)) r.toSyncJson()],
      };

  /// Imports a backup; a row replaces the local one only when it is newer. Returns rows imported.
  Future<int> importBackup(Map<String, Object?> data) async {
    if (data['app'] != 'personal-finance') throw const FormatException('Not a Personal Finance backup');
    var n = 0;
    List<Map<String, Object?>> rows(String t) =>
        ((data[t] as List?) ?? const []).whereType<Map>().map((m) => m.cast<String, Object?>()).toList();
    bool newer(int? local, int incoming) => local == null || incoming > local;
    await _db.transaction(() async {
      for (final j in rows('transactions')) {
        final r = Transaction.fromSyncJson(j);
        if (r.id.isEmpty || !newer(_ledger.transaction(r.id)?.updatedAt, r.updatedAt)) continue;
        await _db.into(_db.transactions).insertOnConflictUpdate(_txRow(r.copyWith(dirty: true)));
        n++;
      }
      for (final j in rows('wallets')) {
        final r = Wallet.fromSyncJson(j);
        if (r.id.isEmpty || !newer(_ledger.wallet(r.id)?.updatedAt, r.updatedAt)) continue;
        await _db.into(_db.wallets).insertOnConflictUpdate(_walletRow(r.copyWith(dirty: true)));
        n++;
      }
      for (final j in rows('categories')) {
        final r = Category.fromSyncJson(j);
        if (r.id.isEmpty || !newer(_ledger.category(r.id)?.updatedAt, r.updatedAt)) continue;
        await _db.into(_db.categories).insertOnConflictUpdate(_categoryRow(r.copyWith(dirty: true)));
        n++;
      }
      for (final j in rows('budgets')) {
        final r = Budget.fromSyncJson(j);
        if (r.id.isEmpty || !newer(_ledger.budget(r.id)?.updatedAt, r.updatedAt)) continue;
        await _db.into(_db.budgets).insertOnConflictUpdate(_budgetRow(r.copyWith(dirty: true)));
        n++;
      }
      for (final t in planTables) {
        for (final j in rows(t)) {
          final r = parsePlan(t, j);
          if (r.id.isEmpty || !newer(_ledger.plan(r.id)?.updatedAt, r.updatedAt)) continue;
          await _db.into(_db.planRows).insertOnConflictUpdate(_planRow(withSyncState(r, dirty: true)));
          n++;
        }
      }
    });
    await _commit();
    return n;
  }

  /* ---------------- Row mapping ---------------- */

  static Transaction _tx(TransactionRow r) => Transaction(
        id: r.id,
        type: EntryType.values.asNameMap()[r.type] ?? EntryType.expense,
        amount: r.amount,
        categoryId: r.categoryId,
        walletId: r.walletId,
        toWalletId: r.toWalletId,
        date: r.date,
        note: r.note,
        createdAt: r.createdAt,
        updatedAt: r.updatedAt,
        deleted: r.deleted,
        dirty: r.dirty,
      );

  static TransactionRow _txRow(Transaction t) => TransactionRow(
        id: t.id,
        updatedAt: t.updatedAt,
        deleted: t.deleted,
        dirty: t.dirty,
        type: t.type.name,
        amount: t.amount,
        categoryId: t.categoryId,
        walletId: t.walletId,
        toWalletId: t.toWalletId,
        date: t.date,
        note: t.note,
        createdAt: t.createdAt,
      );

  static Wallet _wallet(WalletRow r) => Wallet(
      id: r.id, name: r.name, initial: r.initial, icon: r.icon, updatedAt: r.updatedAt, deleted: r.deleted, dirty: r.dirty);

  static WalletRow _walletRow(Wallet w) => WalletRow(
      id: w.id, updatedAt: w.updatedAt, deleted: w.deleted, dirty: w.dirty, name: w.name, initial: w.initial, icon: w.icon);

  static Category _category(CategoryRow r) => Category(
        id: r.id,
        name: r.name,
        type: r.type == 'income' ? EntryType.income : EntryType.expense,
        icon: r.icon,
        color: r.color,
        updatedAt: r.updatedAt,
        deleted: r.deleted,
        dirty: r.dirty,
      );

  static CategoryRow _categoryRow(Category c) => CategoryRow(
        id: c.id,
        updatedAt: c.updatedAt,
        deleted: c.deleted,
        dirty: c.dirty,
        name: c.name,
        type: c.type.name,
        icon: c.icon,
        color: c.color,
      );

  static Budget _budget(BudgetRow r) => Budget(
      id: r.id, categoryId: r.categoryId, limit: r.limit, updatedAt: r.updatedAt, deleted: r.deleted, dirty: r.dirty);

  static BudgetRow _budgetRow(Budget b) => BudgetRow(
      id: b.id, updatedAt: b.updatedAt, deleted: b.deleted, dirty: b.dirty, categoryId: b.categoryId, limit: b.limit);

  static PlanRecord _plan(PlanRow r) {
    final j = (jsonDecode(r.data) as Map).cast<String, Object?>();
    return withSyncState(parsePlan(r.kind, {...j, 'id': r.id, 'updatedAt': r.updatedAt}), deleted: r.deleted, dirty: r.dirty);
  }

  static PlanRow _planRow(PlanRecord r) => PlanRow(
      id: r.id, updatedAt: r.updatedAt, deleted: r.deleted, dirty: r.dirty, kind: tableOf(r), data: jsonEncode(r.toSyncJson()));
}
