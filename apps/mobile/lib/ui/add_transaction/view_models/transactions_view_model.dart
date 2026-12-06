import 'package:vn_finance_parser/vn_finance_parser.dart';

import '../../../data/repositories/inbox_repository.dart';
import '../../../data/repositories/ledger_repository.dart';
import '../../../data/repositories/settings_repository.dart';
import '../../../data/repositories/sync_repository.dart';
import '../../../data/services/ai/cloud_ai_service.dart';
import '../../../data/services/ai/on_device_ai_service.dart';
import '../../../domain/models/ledger.dart';
import '../../../domain/models/records.dart';
import '../../../domain/use_cases/parse_quick_add.dart';
import '../../../utils/dates.dart';
import '../../core/view_model.dart';

/// Result of validating the manual form.
enum TxFormError { amount, category, sameWallet, date }

/// Adding, editing, repeating and deleting transactions; quick-add parsing (FR-001–FR-018).
class TransactionsViewModel extends DerivedViewModel {
  TransactionsViewModel(this._ledger, this._settings, this._inbox, this._sync, this._cloudAi, this._ai)
      : super([_ledger, _settings]);

  final LedgerRepository _ledger;
  final SettingsRepository _settings;
  final InboxRepository _inbox;
  final SyncRepository _sync;
  final CloudAiService _cloudAi;
  final OnDeviceAiService _ai;

  bool _parsing = false;
  bool get parsing => _parsing;

  Ledger get ledger => _ledger.ledger;
  String get defaultWallet => ledger.defaultWallet(_settings.defaultWallet);
  String get addMode => _settings.addMode;
  Future<void> setAddMode(String m) => _settings.setAddMode(m);

  List<Transaction> get frequent => ledger.frequent(today: todayIso());
  List<Category> get topCategories => ledger.topExpenseCategories();

  /// Parses a sentence offline, then with AI when needed.
  Future<QuickDrafts> parse(String text, String Function(String id) displayName) async {
    _parsing = true;
    notifyListeners();
    try {
      final useCase = ParseQuickAddUseCase(
        onDevice: _ai.generate,
        // Online AI runs on the backend and needs a signed-in user.
        online: () => _sync.ready && _sync.online ? _cloudAi.parseQuickAdd : null,
      );
      return await useCase(
        text,
        ledger: ledger,
        defaultWallet: defaultWallet,
        aiEnabled: _settings.aiEnabled,
        displayName: displayName,
      );
    } finally {
      _parsing = false;
      notifyListeners();
    }
  }

  /// True when the online step was skipped because today's limit is used up.
  bool quotaReached(QuickDrafts d) => d.onlineError is CloudAiException && (d.onlineError! as CloudAiException).kind == CloudAiError.quota;

  /// First offline draft of a sentence, used when switching from Quick to Manual.
  Transaction? firstOfflineDraft(String text, String Function(String id) displayName) {
    final r = parseQuickAdd(
      text,
      QuickContext(
        today: todayIso(),
        defaultWallet: defaultWallet,
        learn: ledger.learnedCategory,
        wallets: [for (final w in ledger.wallets) WalletRef(id: w.id, name: displayName(w.id))],
        categories: [for (final c in ledger.categories) CategoryRef(id: c.id, name: displayName(c.id), type: c.type)],
      ),
    );
    final i = r.items.firstOrNull;
    if (i == null) return null;
    return Transaction(
      id: '',
      type: i.type,
      amount: i.amount,
      categoryId: i.categoryId,
      walletId: i.walletId,
      toWalletId: i.toWalletId,
      date: i.date,
      note: i.note,
      createdAt: '',
      updatedAt: 0,
    );
  }

  TxFormError? validate(Transaction t) {
    if (t.amount <= 0) return TxFormError.amount;
    if (!t.isTransfer && t.categoryId.isEmpty) return TxFormError.category;
    if (t.isTransfer && t.walletId == t.toWalletId) return TxFormError.sameWallet;
    if (!isIsoDay(t.date)) return TxFormError.date;
    return null;
  }

  /// Saves a new or edited transaction. [inboxId] removes the inbox item it came from.
  Future<Transaction> save(Transaction t, {String? inboxId}) async {
    final rec = t.copyWith(
      createdAt: t.createdAt.isEmpty ? stamp() : t.createdAt,
      categoryId: t.isTransfer ? '' : t.categoryId,
      toWalletId: t.isTransfer ? t.toWalletId : '',
    );
    if (inboxId != null) {
      await _inbox.confirm(inboxId, edited: rec);
      return rec;
    }
    return _ledger.saveTransaction(rec);
  }

  /// Saves the previewed drafts; returns their ids (for Undo).
  Future<List<String>> saveAll(List<Transaction> drafts) async {
    final list = [
      for (final d in drafts)
        d.copyWith(
          createdAt: stamp(),
          categoryId: d.isTransfer || d.categoryId.isNotEmpty ? d.categoryId : ledger.guessCategory(d.note, d.type),
        ),
    ];
    return (await _ledger.saveTransactions(list)).map((t) => t.id).toList();
  }

  /// One tap: the same transaction again today (FR-016).
  Future<Transaction> repeat(Transaction t) => _ledger.saveTransaction(Transaction(
        id: '',
        type: t.type,
        amount: t.amount,
        categoryId: t.categoryId,
        walletId: t.walletId,
        note: t.note,
        date: todayIso(),
        createdAt: stamp(),
        updatedAt: 0,
      ));

  Future<void> delete(Iterable<String> ids) => _ledger.deleteTransactions(ids);

  /// Undo for an edit or a delete: puts [previous] back as it was (newer timestamp, so it wins
  /// the sync merge).
  Future<void> restore(Transaction previous) => _ledger.saveTransaction(previous.copyWith(deleted: false));
}
