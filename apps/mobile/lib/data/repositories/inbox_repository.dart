import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter/widgets.dart';
import 'package:vn_finance_parser/vn_finance_parser.dart';

import '../../domain/models/records.dart';
import '../../utils/dates.dart';
import '../services/database/app_database.dart';
import '../services/notifications/bank_notification_service.dart';
import 'ledger_repository.dart';
import 'settings_repository.dart';

/// A bank message from a notification, the share sheet or a paste.
class IncomingMessage {
  const IncomingMessage({this.id, this.title = '', required this.text, this.time, this.pkg = '', required this.source});
  final String? id;
  final String title;
  final String text;
  final int? time;
  final String pkg;

  /// `android` | `share` | `paste`.
  final String source;
}

/// Drafts detected from bank messages, waiting for the user (FR-020–FR-026). Device only.
class InboxRepository extends ChangeNotifier with WidgetsBindingObserver {
  InboxRepository(this._db, this._ledger, this._settings, this._notifications);

  final AppDatabase _db;
  final LedgerRepository _ledger;
  final SettingsRepository _settings;
  final BankNotificationService _notifications;
  List<InboxItem> _items = const [];
  StreamSubscription<void>? _sub;

  /// Newest first.
  List<InboxItem> get items => _items;

  /// Called with the number of new items after a pull from the notification queue.
  void Function(int count, {bool recurring})? onNewItems;

  Future<void> start() async {
    await _reload();
    WidgetsBinding.instance.addObserver(this);
    _sub = _notifications.onNotification.listen((_) => pullNotifications());
    unawaited(pullNotifications());
    // Recurring transactions can also arrive by sync or be edited: check whenever data changes.
    _ledger.addListener(_onLedger);
    unawaited(runRecurring());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      pullNotifications();
      runRecurring();
    }
  }

  void _onLedger() {
    final today = todayIso();
    if (_ledger.ledger.recurring.any((r) => r.due(today, max: 1).isNotEmpty)) runRecurring();
  }

  bool _runningRecurring = false;

  /// Turns due occurrences of recurring transactions into transactions (auto) or inbox drafts
  /// (confirm with one tap), at most 12 per item, and remembers the last one (FR-110). Ids are
  /// derived from the occurrence, so two devices never add the same occurrence twice.
  Future<void> runRecurring() async {
    if (_runningRecurring) return;
    _runningRecurring = true;
    try {
      final today = todayIso();
      var drafts = 0;
      for (final r in List.of(_ledger.ledger.recurring)) {
        final dates = r.due(today);
        if (dates.isEmpty) continue;
        final txs = <Transaction>[];
        for (final d in dates) {
          final id = r.txId(d);
          if (_ledger.ledger.transaction(id) != null) continue;
          if (r.auto) {
            txs.add(Transaction(
              id: id,
              type: r.type,
              amount: r.amount,
              categoryId: r.categoryId,
              walletId: r.walletId,
              date: d,
              note: r.note,
              createdAt: stamp(),
              updatedAt: 0,
            ));
          } else if (!_items.any((i) => i.id == id) &&
              await (_db.select(_db.seenIds)..where((s) => s.id.equals(id))).getSingleOrNull() == null) {
            await _db.into(_db.inboxItems).insertOnConflictUpdate(_row(InboxItem(
                  id: id,
                  type: r.type,
                  amount: r.amount,
                  note: r.note,
                  date: d,
                  categoryId: r.categoryId,
                  walletId: r.walletId,
                  source: 'recurring',
                  time: DateTime.now().millisecondsSinceEpoch,
                )));
            drafts++;
          }
        }
        if (txs.isNotEmpty) await _ledger.saveTransactions(txs);
        await _ledger.savePlan(r.copyWith(lastDate: dates.last));
      }
      if (drafts > 0) {
        await _reload();
        onNewItems?.call(drafts, recurring: true);
      }
    } finally {
      _runningRecurring = false;
    }
  }

  Future<void> _reload() async {
    final rows = await (_db.select(_db.inboxItems)..orderBy([(t) => OrderingTerm.desc(t.time)])).get();
    _items = rows.map(_item).toList();
    notifyListeners();
  }

  /// Reads the native queue (Android) into the inbox.
  Future<void> pullNotifications() async {
    final pending = await _notifications.pending();
    if (pending.isEmpty) return;
    var n = 0;
    for (final p in pending) {
      if (await add(IncomingMessage(
          id: 'n:${p.id}', title: p.title, text: p.text, time: p.time, pkg: p.pkg, source: 'android'))) {
        n++;
      }
    }
    await _notifications.remove(pending.map((p) => p.id));
    if (n > 0) onNewItems?.call(n);
  }

  /// Parses a message; returns false if it is not an account movement or was seen already.
  Future<bool> add(IncomingMessage m) async {
    final full = [m.title, m.text].where((s) => s.isNotEmpty).join('\n');
    final time = m.time ?? DateTime.now().millisecondsSinceEpoch;
    final p = parseBankMessage(full, received: DateTime.fromMillisecondsSinceEpoch(time));
    if (p == null) return false;
    final id = m.id ?? _hash('$full|${m.time ?? ''}');
    if (_items.any((i) => i.id == id)) return false;
    if (await (_db.select(_db.seenIds)..where((s) => s.id.equals(id))).getSingleOrNull() != null) return false;
    // The same movement reported twice (e.g. SMS + app notification) within 10 minutes.
    if (_items.any((i) => i.amount == p.amount && i.type == p.type && i.date == p.date && (i.time - time).abs() < 600000)) {
      return false;
    }
    final ledger = _ledger.ledger;
    final item = InboxItem(
      id: id,
      type: p.type,
      amount: p.amount,
      note: p.note,
      date: p.date,
      balance: p.balance,
      categoryId: ledger.guessCategory(p.note, p.type),
      walletId: _walletForSource(m),
      source: m.source,
      time: time,
      raw: full.length > 600 ? full.substring(0, 600) : full,
    );
    await _db.into(_db.inboxItems).insertOnConflictUpdate(_row(item));
    await _reload();
    return true;
  }

  /// E-wallet apps go to the wallet with the same name, everything else to the default wallet.
  String _walletForSource(IncomingMessage m) {
    final ledger = _ledger.ledger;
    final text = '${m.pkg} ${m.title}'.replaceAll(RegExp(r'\s'), '');
    for (final k in const ['momo', 'zalopay', 'shopeepay', 'viettelmoney', 'vnpay']) {
      if (RegExp(k, caseSensitive: false).hasMatch(text)) {
        final w = ledger.wallets
            .where((x) => RegExp(k, caseSensitive: false).hasMatch(x.name.replaceAll(RegExp(r'\s'), '')))
            .firstOrNull;
        if (w != null) return w.id;
      }
    }
    return ledger.defaultWallet(_settings.defaultWallet);
  }

  /// Saves the item as a transaction (optionally with changes or another [categoryId]) and
  /// removes it. Returns the saved transaction's id, or null if the item is gone.
  Future<String?> confirm(String id, {Transaction? edited, String? categoryId}) async {
    final it = _items.where((i) => i.id == id).firstOrNull;
    if (it == null) return null;
    final saved = await _ledger.saveTransaction(edited?.copyWith(id: it.source == 'recurring' ? it.id : edited.id) ??
        Transaction(
          id: it.source == 'recurring' ? it.id : '',
          type: it.type,
          amount: it.amount,
          categoryId: categoryId ?? it.categoryId,
          walletId: it.walletId,
          date: it.date,
          note: it.note,
          createdAt: stamp(),
          updatedAt: 0,
        ));
    await dismiss(id);
    return saved.id;
  }

  /// Confirms everything; returns (item, saved transaction id) pairs for Undo.
  Future<List<(InboxItem, String)>> confirmAll() async {
    final out = <(InboxItem, String)>[];
    for (final it in List.of(_items)) {
      final tx = await confirm(it.id);
      if (tx != null) out.add((it, tx));
    }
    return out;
  }

  /// Undo for confirm / skip: puts the item back in the inbox (and forgets it was seen).
  Future<void> restore(InboxItem item) async {
    await (_db.delete(_db.seenIds)..where((s) => s.id.equals(item.id))).go();
    await _db.into(_db.inboxItems).insertOnConflictUpdate(_row(item));
    await _reload();
  }

  /// Removes without saving; the id is remembered so it is never offered again.
  Future<void> dismiss(String id) async {
    await (_db.delete(_db.inboxItems)..where((t) => t.id.equals(id))).go();
    await _db.into(_db.seenIds).insertOnConflictUpdate(SeenRow(id: id, at: DateTime.now().millisecondsSinceEpoch));
    // Keep the seen list bounded.
    await _db.customStatement('DELETE FROM seen_ids WHERE id NOT IN (SELECT id FROM seen_ids ORDER BY at DESC LIMIT 800)');
    await _reload();
  }

  static String _hash(String s) {
    var h = 0;
    for (final r in s.runes) {
      h = (h * 31 + r) & 0xffffffff;
    }
    return 'x${h.toRadixString(36)}';
  }

  static InboxItem _item(InboxRow r) => InboxItem(
        id: r.id,
        type: EntryType.values.asNameMap()[r.type] ?? EntryType.expense,
        amount: r.amount,
        note: r.note,
        date: r.date,
        balance: r.balance,
        categoryId: r.categoryId,
        walletId: r.walletId,
        source: r.source,
        time: r.time,
        raw: r.raw,
      );

  static InboxRow _row(InboxItem i) => InboxRow(
        id: i.id,
        type: i.type.name,
        amount: i.amount,
        note: i.note,
        date: i.date,
        balance: i.balance,
        categoryId: i.categoryId,
        walletId: i.walletId,
        source: i.source,
        time: i.time,
        raw: i.raw,
      );

  @override
  void dispose() {
    _ledger.removeListener(_onLedger);
    _sub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
