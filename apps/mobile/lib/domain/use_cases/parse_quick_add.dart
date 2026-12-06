import 'dart:convert';

import 'package:vn_finance_parser/vn_finance_parser.dart';

import '../../utils/dates.dart';
import '../models/ledger.dart';
import '../models/records.dart';

/// Where the drafts came from (shown as a badge in the preview).
enum ParseSource { offline, onDevice, online }

class QuickDrafts {
  const QuickDrafts(this.items, this.source, [this.onlineError, this.confident = false]);
  final List<Transaction> items;
  final ParseSource source;

  /// The offline parser was highly confident (no AI involved): safe to save without a preview.
  final bool confident;

  /// Why the online step failed (the offline / on-device result is kept), or null.
  final Object? onlineError;
}

/// Turns a quick-add sentence into draft transactions (FR-011–FR-014):
/// offline parser first; if it is not confident and AI is on, the on-device model (Gemini Nano),
/// and only if that gives nothing, the backend (signed-in users).
class ParseQuickAddUseCase {
  ParseQuickAddUseCase({required this.onDevice, required this.online});

  /// Generates text with the on-device model, or null if unavailable.
  final Future<String?> Function(String prompt) onDevice;

  /// Asks the backend (Python function → Gemini) with the sentence and the category / wallet
  /// names; null when not possible (signed out, offline). Returns `{items: [...]}`.
  final Future<Object?> Function(Map<String, Object?> request)? Function() online;

  Future<QuickDrafts> call(
    String text, {
    required Ledger ledger,
    required String defaultWallet,
    required bool aiEnabled,
    required String Function(String id) displayName,
  }) async {
    final today = todayIso();
    final local = parseQuickAdd(
      text,
      QuickContext(
        today: today,
        defaultWallet: defaultWallet,
        learn: ledger.learnedCategory,
        wallets: [for (final w in ledger.wallets) WalletRef(id: w.id, name: displayName(w.id))],
        categories: [for (final c in ledger.categories) CategoryRef(id: c.id, name: displayName(c.id), type: c.type)],
      ),
    );
    var items = local.items.map((i) => _fromQuick(i, ledger)).toList();
    var source = ParseSource.offline;
    Object? onlineError;

    if (local.confidence != Confidence.high && aiEnabled) {
      final prompt = buildPrompt(text, ledger, defaultWallet, displayName);
      final nano = await onDevice(prompt);
      final fromNano = nano == null ? const <Transaction>[] : mapAiItems(extractJson(nano), ledger, defaultWallet, displayName);
      if (fromNano.isNotEmpty) {
        items = fromNano;
        source = ParseSource.onDevice;
      } else {
        final ask = online();
        if (ask != null) {
          try {
            final fromCloud = mapAiItems(
              await ask(onlineRequest(text, ledger, defaultWallet, displayName)),
              ledger,
              defaultWallet,
              displayName,
            );
            if (fromCloud.isNotEmpty) {
              items = fromCloud;
              source = ParseSource.online;
            }
          } catch (e) {
            onlineError = e;
          }
        }
      }
    }
    return QuickDrafts(items, source, onlineError, source == ParseSource.offline && local.confidence == Confidence.high);
  }

  Transaction _fromQuick(QuickItem i, Ledger ledger) => Transaction(
        id: '',
        type: i.type,
        amount: i.amount,
        categoryId: i.type == EntryType.transfer || i.categoryId.isNotEmpty ? i.categoryId : ledger.guessCategory(i.note, i.type),
        walletId: i.walletId,
        toWalletId: i.toWalletId,
        date: i.date,
        note: i.note,
        createdAt: '',
        updatedAt: 0,
      );

  static const _weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

  static String buildPrompt(String text, Ledger ledger, String defaultWallet, String Function(String id) name) {
    String cats(EntryType t) => ledger.categoriesOf(t).map((c) => name(c.id)).join(', ');
    final note = text.replaceAll(RegExp('[«»]'), '');
    return '''You turn a short note about money (Vietnamese or English) into transactions for a personal finance app.
Today is ${todayIso()} (${_weekdays[DateTime.now().weekday - 1]}). Currency: VND. "k", "nghìn", "ngàn" = x1,000. "tr", "triệu", "củ" = x1,000,000. "1tr2" = 1,200,000.
Expense categories: ${cats(EntryType.expense)}.
Income categories: ${cats(EntryType.income)}.
Wallets: ${ledger.wallets.map((w) => name(w.id)).join(', ')}. If no wallet is mentioned, use "${name(defaultWallet)}".
Rules: one item per amount spent or received. If the user paid only a share of a bill, use the user's share. Moving money between the user's own wallets is type "transfer" with "wallet" (from) and "toWallet" (to). "date" is YYYY-MM-DD; resolve words like "yesterday", "hôm qua", "thứ 7". "note" is a short description in the user's own words and language. Pick "category" exactly from the lists above.
Answer with JSON only, no explanation:
{"items":[{"type":"expense|income|transfer","amount":0,"category":"","wallet":"","toWallet":"","date":"YYYY-MM-DD","note":""}]}
Note: «${note.length > 500 ? note.substring(0, 500) : note}»''';
  }

  /// What the backend needs to build its prompt (it never receives amounts or history).
  static Map<String, Object?> onlineRequest(
    String text,
    Ledger ledger,
    String defaultWallet,
    String Function(String id) name,
  ) =>
      {
        'text': text.length > 500 ? text.substring(0, 500) : text,
        'today': todayIso(),
        'expenseCategories': [for (final c in ledger.categoriesOf(EntryType.expense)) name(c.id)],
        'incomeCategories': [for (final c in ledger.categoriesOf(EntryType.income)) name(c.id)],
        'wallets': [for (final w in ledger.wallets) name(w.id)],
        'defaultWallet': name(defaultWallet),
      };

  /// First `{…}` block of a model answer, decoded; null if none.
  static Object? extractJson(String text) {
    final m = RegExp(r'\{[\s\S]*\}').firstMatch(text);
    if (m == null) return null;
    try {
      return jsonDecode(m[0]!);
    } catch (_) {
      return null;
    }
  }

  /// Validates AI output and maps names to ids (accepts English or Vietnamese names).
  static List<Transaction> mapAiItems(Object? obj, Ledger ledger, String defaultWallet, String Function(String id) name) {
    final raw = obj is Map && obj['items'] is List ? obj['items'] as List : const [];
    String norm(Object? x) => fold('${x ?? ''}').toLowerCase().trim();
    T? findBy<T>(List<T> list, String Function(T) id, String Function(T) storedName, Object? wanted) {
      final n = norm(wanted);
      if (n.isEmpty) return null;
      List<String> names(T x) => [norm(storedName(x)), norm(name(id(x)))];
      return list.where((x) => names(x).contains(n)).firstOrNull ??
          list.where((x) => names(x).any((k) => k.isNotEmpty && (k.contains(n) || n.contains(k)))).firstOrNull;
    }

    final out = <Transaction>[];
    for (final it in raw.whereType<Map>()) {
      var type = EntryType.values.asNameMap()[it['type']] ?? EntryType.expense;
      final a = it['amount'];
      final amount = a is num ? a.round() : amountOf('${a ?? ''}'.replaceAll(RegExp(r'[^\d.,]'), ''), '');
      final rawNote = '${it['note'] ?? ''}';
      final note = rawNote.length > 140 ? rawNote.substring(0, 140) : rawNote;
      final wallet = findBy<Wallet>(ledger.wallets, (w) => w.id, (w) => w.name, it['wallet']);
      final toWallet = type == EntryType.transfer ? findBy<Wallet>(ledger.wallets, (w) => w.id, (w) => w.name, it['toWallet']) : null;
      if (type == EntryType.transfer && (toWallet == null || wallet?.id == toWallet.id)) type = EntryType.expense;
      final cat = type == EntryType.transfer
          ? null
          : findBy<Category>(ledger.categoriesOf(type), (c) => c.id, (c) => c.name, it['category']);
      final date = '${it['date'] ?? ''}';
      if (amount <= 0) continue;
      out.add(Transaction(
        id: '',
        type: type,
        amount: amount,
        note: note,
        categoryId: type == EntryType.transfer ? '' : (cat?.id ?? ledger.guessCategory(note, type)),
        walletId: wallet?.id ?? defaultWallet,
        toWalletId: type == EntryType.transfer ? toWallet!.id : '',
        date: isIsoDay(date) ? date : todayIso(),
        createdAt: '',
        updatedAt: 0,
      ));
    }
    return out;
  }
}
