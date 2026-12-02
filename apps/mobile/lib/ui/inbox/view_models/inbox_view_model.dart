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

  Future<void> confirm(String id) => _inbox.confirm(id);
  Future<int> confirmAll() => _inbox.confirmAll();
  Future<void> skip(String id) => _inbox.dismiss(id);

  /// false = no transaction found in the text.
  Future<bool> addText(String text, {String source = 'paste'}) =>
      _inbox.add(IncomingMessage(text: text, source: source));
}
