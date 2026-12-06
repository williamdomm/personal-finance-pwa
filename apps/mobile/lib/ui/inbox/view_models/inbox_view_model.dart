import 'package:vn_finance_parser/vn_finance_parser.dart';

import '../../../data/repositories/inbox_repository.dart';
import '../../../data/repositories/ledger_repository.dart';
import '../../../domain/models/ledger.dart';
import '../../../domain/models/records.dart';
import '../../core/view_model.dart';

/// Bank inbox: review, confirm, skip, paste (FR-022–FR-026).
class InboxViewModel extends DerivedViewModel {
  InboxViewModel(this._inbox, this._ledger) : super([_inbox, _ledger]);

  final InboxRepository _inbox;
  final LedgerRepository _ledger;

  List<InboxItem> get items => _inbox.items;
  Ledger get ledger => _ledger.ledger;

  /// Up to [n] one-tap category choices for an item: the learned / keyword guess first, then
  /// the most used categories of its type, "Other" last.
  List<Category> suggestions(InboxItem it, {int n = 4}) {
    if (it.type == EntryType.transfer) return const [];
    final l = ledger;
    final ordered = it.type == EntryType.expense ? l.topExpenseCategories(limit: 99) : l.categoriesOf(EntryType.income);
    bool other(Category c) => c.id.startsWith('c_other');
    final out = <Category>[
      ?l.category(it.categoryId),
      ...ordered.where((c) => c.id != it.categoryId && !other(c)),
      ...ordered.where((c) => c.id != it.categoryId && other(c)),
    ];
    return out.take(n).toList();
  }

  /// Confirms with an optional other category; returns an Undo callback.
  Future<Future<void> Function()> confirm(InboxItem it, {String? categoryId}) async {
    final tx = await _inbox.confirm(it.id, categoryId: categoryId);
    return () async {
      if (tx != null) await _ledger.deleteTransactions([tx]);
      await _inbox.restore(it);
    };
  }

  Future<(int, Future<void> Function())> confirmAll() async {
    final done = await _inbox.confirmAll();
    return (
      done.length,
      () async {
        await _ledger.deleteTransactions([for (final d in done) d.$2]);
        for (final d in done) {
          await _inbox.restore(d.$1);
        }
      }
    );
  }

  Future<Future<void> Function()> skip(InboxItem it) async {
    await _inbox.dismiss(it.id);
    return () => _inbox.restore(it);
  }

  /// false = no transaction found in the text.
  Future<bool> addText(String text, {String source = 'paste'}) =>
      _inbox.add(IncomingMessage(text: text, source: source));
}
