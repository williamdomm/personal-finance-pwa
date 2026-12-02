/// Direction of a money movement.
enum EntryType {
  expense,
  income,
  transfer;

  /// Parses the stored name (`expense` | `income` | `transfer`).
  static EntryType fromName(String name) => values.byName(name);
}

/// A bank / e-wallet message turned into a draft transaction.
class BankMessage {
  const BankMessage({
    required this.type,
    required this.amount,
    required this.note,
    required this.date,
    this.balance,
  });

  /// [EntryType.income] or [EntryType.expense].
  final EntryType type;

  /// Amount in VND.
  final int amount;

  /// Description / counterpart, max 140 characters.
  final String note;

  /// `YYYY-MM-DD`: the date written in the message, else the day it arrived.
  final String date;

  /// Account balance after the movement, when the message states it.
  final int? balance;

  @override
  String toString() => 'BankMessage($type, $amount, "$note", $date, balance: $balance)';
}

/// A wallet as seen by the quick-add parser.
class WalletRef {
  const WalletRef({required this.id, required this.name});
  final String id;
  final String name;
}

/// A category as seen by the quick-add parser.
class CategoryRef {
  const CategoryRef({required this.id, required this.name, required this.type});
  final String id;
  final String name;

  /// [EntryType.expense] or [EntryType.income].
  final EntryType type;
}

/// Returns a category id learned from the user's own history for this note, or null.
typedef LearnCategory = String? Function(String note, EntryType type);

/// Everything the quick-add parser needs to know about the user's data.
class QuickContext {
  const QuickContext({
    required this.today,
    required this.wallets,
    required this.categories,
    required this.defaultWallet,
    this.learn,
  });

  /// `YYYY-MM-DD`.
  final String today;
  final List<WalletRef> wallets;
  final List<CategoryRef> categories;

  /// Wallet id used when the sentence names none.
  final String defaultWallet;
  final LearnCategory? learn;
}

/// One draft transaction from a quick-add sentence.
class QuickItem {
  QuickItem({
    required this.type,
    required this.amount,
    required this.categoryId,
    required this.walletId,
    required this.toWalletId,
    required this.date,
    required this.note,
  });

  final EntryType type;
  final int amount;

  /// Empty for transfers or when unknown.
  final String categoryId;
  final String walletId;

  /// Only for transfers, else empty.
  final String toWalletId;

  /// `YYYY-MM-DD`.
  String date;
  final String note;

  @override
  String toString() => 'QuickItem($type, $amount, cat: $categoryId, $walletId→$toWalletId, $date, "$note")';
}

/// How sure the offline parser is. Low confidence → the app may ask AI.
enum Confidence { high, low }

/// Result of parsing one quick-add sentence.
class QuickResult {
  const QuickResult(this.items, this.confidence);
  final List<QuickItem> items;
  final Confidence confidence;
}
