import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

/// Columns shared by every synced table (id, last-write-wins key, tombstone, dirty flag).
mixin SyncColumns on Table {
  TextColumn get id => text()();
  IntColumn get updatedAt => integer()();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();
  BoolColumn get dirty => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('TransactionRow')
@TableIndex(name: 'tx_date', columns: {#date})
@TableIndex(name: 'tx_dirty', columns: {#dirty})
class Transactions extends Table with SyncColumns {
  TextColumn get type => text()();
  IntColumn get amount => integer()();
  TextColumn get categoryId => text().withDefault(const Constant(''))();
  TextColumn get walletId => text()();
  TextColumn get toWalletId => text().withDefault(const Constant(''))();
  TextColumn get date => text()();
  TextColumn get note => text().withDefault(const Constant(''))();
  TextColumn get createdAt => text().withDefault(const Constant(''))();
}

@DataClassName('WalletRow')
class Wallets extends Table with SyncColumns {
  TextColumn get name => text()();
  IntColumn get initial => integer().withDefault(const Constant(0))();
  TextColumn get icon => text().withDefault(const Constant('💳'))();
}

@DataClassName('CategoryRow')
class Categories extends Table with SyncColumns {
  TextColumn get name => text()();
  TextColumn get type => text()();
  TextColumn get icon => text().withDefault(const Constant('📦'))();
  TextColumn get color => text().withDefault(const Constant('#94a3b8'))();
}

@DataClassName('BudgetRow')
class Budgets extends Table with SyncColumns {
  TextColumn get categoryId => text()();
  IntColumn get limit => integer().named('limit_amount')();
}

/// Recurring transactions, debts and savings goals: one row per record, the record itself as
/// JSON in the sync format ([kind] = sync table: `recurring` | `debts` | `goals`).
@DataClassName('PlanRow')
class PlanRows extends Table with SyncColumns {
  TextColumn get kind => text()();
  TextColumn get data => text()();
}

/// Drafts from bank messages (device only).
@DataClassName('InboxRow')
class InboxItems extends Table {
  TextColumn get id => text()();
  TextColumn get type => text()();
  IntColumn get amount => integer()();
  TextColumn get note => text().withDefault(const Constant(''))();
  TextColumn get date => text()();
  IntColumn get balance => integer().nullable()();
  TextColumn get categoryId => text()();
  TextColumn get walletId => text()();
  TextColumn get source => text()();
  IntColumn get time => integer()();
  TextColumn get raw => text().withDefault(const Constant(''))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Ids of inbox items already handled, so the same message is never offered twice.
@DataClassName('SeenRow')
class SeenIds extends Table {
  TextColumn get id => text()();
  IntColumn get at => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Small key-value store for app state that belongs with the data (sync cursor, seeded flag).
@DataClassName('MetaRow')
class Meta extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

@DriftDatabase(tables: [Transactions, Wallets, Categories, Budgets, PlanRows, InboxItems, SeenIds, Meta])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? driftDatabase(name: 'personal_finance'));

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onUpgrade: (m, from, to) async {
          if (from < 2) await m.createTable(planRows);
        },
      );

  Future<String?> getMeta(String key) async =>
      (await (select(meta)..where((m) => m.key.equals(key))).getSingleOrNull())?.value;

  Future<void> setMeta(String key, String value) =>
      into(meta).insertOnConflictUpdate(MetaCompanion.insert(key: key, value: value));

  Future<void> deleteMeta(String key) => (delete(meta)..where((m) => m.key.equals(key))).go();
}
