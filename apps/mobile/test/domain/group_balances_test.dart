import 'package:flutter_test/flutter_test.dart';
import 'package:personal_finance/domain/models/group.dart';
import 'package:personal_finance/domain/use_cases/group_balances.dart';

GroupExpense exp(String paidBy, int amount, Map<String, int> split, {bool deleted = false}) =>
    GroupExpense(id: 'e', title: 't', amount: amount, paidBy: paidBy, split: split, date: '2026-12-05', createdBy: paidBy, deleted: deleted);

void main() {
  test('net balances match the backend rule and always sum to zero', () {
    final net = netBalances(
      [
        exp('an', 300, {'an': 100, 'binh': 100, 'chi': 100}),
        exp('binh', 60, {'an': 30, 'binh': 30}),
        exp('chi', 999, {'chi': 999}, deleted: true),
      ],
      const [Settlement(id: 's', from: 'chi', to: 'an', amount: 100, date: '2026-12-05')],
    );
    expect(net, {'an': 70, 'binh': -70, 'chi': 0});
    expect(net.values.reduce((a, b) => a + b), 0);
  });

  test('debts are settled with at most members − 1 payments', () {
    final plan = simplifyDebts({'an': 500, 'binh': -200, 'chi': -200, 'dung': -100});
    expect(plan, const [Transfer('binh', 'an', 200), Transfer('chi', 'an', 200), Transfer('dung', 'an', 100)]);
    final chain = simplifyDebts({'an': 100, 'binh': 0, 'chi': -100});
    expect(chain, const [Transfer('chi', 'an', 100)]);
    expect(simplifyDebts({'an': 0, 'binh': 0}), isEmpty);
  });

  test('preview split matches the server: equal, shares, exact', () {
    expect(previewSplit(100000, SplitMode.equal, ['an', 'binh', 'chi'], const {}), {'an': 33334, 'binh': 33333, 'chi': 33333});
    expect(previewSplit(1000000, SplitMode.shares, ['an', 'binh', 'chi'], const {'an': 2}), {'an': 500000, 'binh': 250000, 'chi': 250000});
    final odd = previewSplit(100, SplitMode.shares, ['an', 'binh', 'chi'], const {})!;
    expect(odd.values.reduce((a, b) => a + b), 100);
    expect(previewSplit(90000, SplitMode.exact, ['an', 'binh'], const {'an': 60000, 'binh': 30000}), {'an': 60000, 'binh': 30000});
    expect(previewSplit(90000, SplitMode.exact, ['an', 'binh'], const {'an': 60000}), isNull);
    expect(previewSplit(0, SplitMode.equal, ['an'], const {}), isNull);
  });
}
