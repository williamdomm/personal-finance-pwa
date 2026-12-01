import 'package:flutter_test/flutter_test.dart';
import 'package:personal_finance/domain/models/ledger.dart';
import 'package:personal_finance/domain/models/records.dart';
import 'package:personal_finance/domain/models/seed.dart';
import 'package:personal_finance/domain/use_cases/parse_quick_add.dart';
import 'package:vn_finance_parser/vn_finance_parser.dart';

Transaction tx(String id, EntryType type, int amount, String date,
        {String cat = 'c_food', String wallet = 'w_bank', String to = '', String note = '', bool deleted = false}) =>
    Transaction(
      id: id,
      type: type,
      amount: amount,
      categoryId: cat,
      walletId: wallet,
      toWalletId: to,
      date: date,
      note: note,
      createdAt: '$date 10:00:00',
      updatedAt: 1,
      deleted: deleted,
    );

void main() {
  final wallets = seedWalletRecords().map((w) => w.id == 'w_cash' ? w.copyWith(initial: 500000) : w).toList();
  final ledger = Ledger(
    transactions: [
      tx('t1', EntryType.income, 28000000, '2026-11-01', cat: 'c_salary'),
      tx('t2', EntryType.expense, 45000, '2026-11-02', wallet: 'w_cash', note: 'Phở'),
      tx('t3', EntryType.expense, 50000, '2026-11-03', note: 'HIGHLANDS COFFEE Q1'),
      tx('t4', EntryType.transfer, 2000000, '2026-11-04', cat: '', to: 'w_cash'),
      tx('t5', EntryType.expense, 7500000, '2026-10-01', cat: 'c_housing'),
      tx('t6', EntryType.expense, 999, '2026-11-05', deleted: true),
    ],
    wallets: wallets,
    categories: seedCategoryRecords(),
    budgets: [const Budget(id: 'b1', categoryId: 'c_food', limit: 100000, updatedAt: 1)],
  );

  test('balances include opening balance, income, expenses and transfers; skip deleted', () {
    expect(ledger.walletBalance('w_bank'), 28000000 - 50000 - 2000000 - 7500000);
    expect(ledger.walletBalance('w_cash'), 500000 - 45000 + 2000000);
    expect(ledger.totalBalance, 500000 + 28000000 - 45000 - 50000 - 7500000);
  });

  test('month totals ignore transfers', () {
    final t = Totals.of(ledger.monthTx('2026-11'));
    expect(t.income, 28000000);
    expect(t.expense, 95000);
  });

  test('budget usage and level', () {
    final u = ledger.budgetUsage('2026-11').single;
    expect(u.spent, 95000);
    expect(u.level, BudgetLevel.warning);
  });

  test('learned category by merchant key', () {
    expect(ledger.learnedCategory('Highlands Coffee Vincom', EntryType.expense), 'c_food');
    expect(ledger.guessCategory('totally unknown', EntryType.expense), 'c_other_expense');
  });

  test('transactions are newest first', () {
    expect(ledger.transactions.map((t) => t.id), ['t4', 't3', 't2', 't1', 't5']);
  });

  test('AI items are mapped to ids and validated', () {
    final items = ParseQuickAddUseCase.mapAiItems(
      {
        'items': [
          {'type': 'expense', 'amount': 120000, 'category': 'Ăn uống', 'wallet': 'Cash', 'date': '2026-11-29', 'note': 'lẩu'},
          {'type': 'transfer', 'amount': '500k', 'wallet': 'Bank', 'toWallet': 'Bank'},
          {'type': 'income', 'amount': 0},
        ],
      },
      ledger,
      'w_bank',
      (id) => {'c_food': 'Ăn uống', 'w_cash': 'Tiền mặt'}[id] ?? (seedEnglishNames[id] ?? id),
    );
    expect(items, hasLength(2));
    expect(items[0].categoryId, 'c_food');
    expect(items[0].walletId, 'w_cash');
    expect(items[0].date, '2026-11-29');
    // A transfer to the same wallet becomes an expense.
    expect(items[1].type, EntryType.expense);
    expect(items[1].amount, 500000);
  });

  test('sync JSON round trip keeps the v1 format', () {
    final t = tx('t9', EntryType.expense, 1000, '2026-11-30', note: 'x', deleted: true);
    final j = t.toSyncJson();
    expect(j['deleted'], 1);
    expect(j['type'], 'expense');
    expect(Transaction.fromSyncJson(j).copyWith(dirty: false), t);
  });
}
