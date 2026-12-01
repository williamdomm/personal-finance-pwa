import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:vn_finance_parser/vn_finance_parser.dart';

part 'records.freezed.dart';

/// Converts the v1 / Sheet integer flag (`0` | `1`) to bool.
bool _flag(Object? v) => v == true || v == 1 || v == '1';

int _int(Object? v) => v is num ? v.round() : int.tryParse('$v'.replaceAll(RegExp(r'[^\d-]'), '')) ?? 0;

String _str(Object? v) => v == null ? '' : '$v';

/// A money movement. Amounts are integer VND (NFR-023).
@freezed
abstract class Transaction with _$Transaction {
  const Transaction._();

  const factory Transaction({
    required String id,
    required EntryType type,
    required int amount,
    @Default('') String categoryId,
    required String walletId,
    @Default('') String toWalletId,

    /// `YYYY-MM-DD`, local date.
    required String date,
    @Default('') String note,

    /// Local `YYYY-MM-DD HH:MM:SS`; orders transactions of the same day.
    required String createdAt,

    /// Epoch ms of the last edit – the last-write-wins key.
    required int updatedAt,
    @Default(false) bool deleted,

    /// Changed locally and not yet confirmed by the sync server.
    @Default(false) bool dirty,
  }) = _Transaction;

  bool get isTransfer => type == EntryType.transfer;

  /// Record in the sync / backup format shared with v1 and the Google Sheet.
  Map<String, Object?> toSyncJson() => {
        'id': id,
        'type': type.name,
        'amount': amount,
        'categoryId': categoryId,
        'walletId': walletId,
        'toWalletId': toWalletId,
        'date': date,
        'note': note,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
        'deleted': deleted ? 1 : 0,
      };

  static Transaction fromSyncJson(Map<String, Object?> j) => Transaction(
        id: _str(j['id']),
        type: EntryType.values.asNameMap()[j['type']] ?? EntryType.expense,
        amount: _int(j['amount']),
        categoryId: _str(j['categoryId']),
        walletId: _str(j['walletId']),
        toWalletId: _str(j['toWalletId']),
        date: _str(j['date']),
        note: _str(j['note']),
        createdAt: _str(j['createdAt']),
        updatedAt: _int(j['updatedAt']),
        deleted: _flag(j['deleted']),
      );
}

/// A place money lives: cash, a bank account, an e-wallet.
@freezed
abstract class Wallet with _$Wallet {
  const Wallet._();

  const factory Wallet({
    required String id,
    required String name,

    /// Opening balance in VND (may be negative, e.g. a credit card).
    @Default(0) int initial,
    @Default('💳') String icon,
    required int updatedAt,
    @Default(false) bool deleted,
    @Default(false) bool dirty,
  }) = _Wallet;

  Map<String, Object?> toSyncJson() =>
      {'id': id, 'name': name, 'initial': initial, 'icon': icon, 'updatedAt': updatedAt, 'deleted': deleted ? 1 : 0};

  static Wallet fromSyncJson(Map<String, Object?> j) => Wallet(
        id: _str(j['id']),
        name: _str(j['name']),
        initial: _int(j['initial']),
        icon: _str(j['icon']).isEmpty ? '💳' : _str(j['icon']),
        updatedAt: _int(j['updatedAt']),
        deleted: _flag(j['deleted']),
      );
}

/// An expense or income category.
@freezed
abstract class Category with _$Category {
  const Category._();

  const factory Category({
    required String id,
    required String name,

    /// [EntryType.expense] or [EntryType.income].
    required EntryType type,
    @Default('📦') String icon,

    /// `#rrggbb`.
    @Default('#94a3b8') String color,
    required int updatedAt,
    @Default(false) bool deleted,
    @Default(false) bool dirty,
  }) = _Category;

  Map<String, Object?> toSyncJson() => {
        'id': id,
        'name': name,
        'type': type.name,
        'icon': icon,
        'color': color,
        'updatedAt': updatedAt,
        'deleted': deleted ? 1 : 0,
      };

  static Category fromSyncJson(Map<String, Object?> j) => Category(
        id: _str(j['id']),
        name: _str(j['name']),
        type: j['type'] == 'income' ? EntryType.income : EntryType.expense,
        icon: _str(j['icon']).isEmpty ? '📦' : _str(j['icon']),
        color: RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(_str(j['color'])) ? _str(j['color']) : '#94a3b8',
        updatedAt: _int(j['updatedAt']),
        deleted: _flag(j['deleted']),
      );
}

/// A monthly spending limit for one expense category.
@freezed
abstract class Budget with _$Budget {
  const Budget._();

  const factory Budget({
    required String id,
    required String categoryId,
    required int limit,
    required int updatedAt,
    @Default(false) bool deleted,
    @Default(false) bool dirty,
  }) = _Budget;

  Map<String, Object?> toSyncJson() =>
      {'id': id, 'categoryId': categoryId, 'limit': limit, 'updatedAt': updatedAt, 'deleted': deleted ? 1 : 0};

  static Budget fromSyncJson(Map<String, Object?> j) => Budget(
        id: _str(j['id']),
        categoryId: _str(j['categoryId']),
        limit: _int(j['limit']),
        updatedAt: _int(j['updatedAt']),
        deleted: _flag(j['deleted']),
      );
}

/// A draft transaction detected from a bank message, waiting for confirmation. Device only.
@freezed
abstract class InboxItem with _$InboxItem {
  const InboxItem._();

  const factory InboxItem({
    required String id,
    required EntryType type,
    required int amount,
    @Default('') String note,
    required String date,
    int? balance,
    required String categoryId,
    required String walletId,

    /// `android` | `share` | `paste` | `demo`.
    required String source,

    /// Epoch ms when it arrived.
    required int time,

    /// Original text, max 600 characters.
    @Default('') String raw,
  }) = _InboxItem;
}
