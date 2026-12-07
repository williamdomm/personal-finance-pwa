import 'package:flutter_test/flutter_test.dart';
import 'package:personal_finance/domain/models/plans.dart';
import 'package:vn_finance_parser/vn_finance_parser.dart';

Recurring rec({Freq freq = Freq.monthly, String start = '2026-01-31', String last = ''}) => Recurring(
      id: 'rc1',
      type: EntryType.expense,
      amount: 250000,
      walletId: 'w_bank',
      freq: freq,
      startDate: start,
      lastDate: last,
      updatedAt: 1,
    );

void main() {
  group('Recurring', () {
    test('monthly keeps the day, clamped to short months', () {
      final r = rec();
      expect([for (var n = 0; n < 4; n++) r.occurrence(n)], ['2026-01-31', '2026-02-28', '2026-03-31', '2026-04-30']);
    });

    test('weekly and yearly', () {
      expect(rec(freq: Freq.weekly, start: '2026-12-01').occurrence(2), '2026-12-15');
      expect(rec(freq: Freq.yearly, start: '2024-02-29').occurrence(1), '2025-02-28');
    });

    test('due lists the occurrences after lastDate up to today', () {
      expect(rec(start: '2026-10-05').due('2026-12-06'), ['2026-10-05', '2026-11-05', '2026-12-05']);
      expect(rec(start: '2026-10-05', last: '2026-11-05').due('2026-12-06'), ['2026-12-05']);
      expect(rec(start: '2026-12-10').due('2026-12-06'), isEmpty);
      expect(rec(start: '2026-10-05', last: '2026-11-05').next('2026-12-06'), '2026-12-05');
    });

    test('stable transaction id per occurrence', () {
      expect(rec().txId('2026-12-05'), 'rrc1_20261205');
    });

    test('sync json round trip', () {
      final r = rec().copyWith(auto: true, note: 'Internet');
      final back = Recurring.fromSyncJson(r.toSyncJson());
      expect(back.toSyncJson(), r.toSyncJson());
    });
  });

  group('Debt', () {
    test('left, settled and overdue', () {
      final d = Debt(
        id: 'd1',
        person: 'Minh',
        kind: DebtKind.lent,
        amount: 500000,
        date: '2026-12-01',
        dueDate: '2026-12-05',
        payments: const [Entry('2026-12-03', 200000)],
        updatedAt: 1,
      );
      expect(d.left, 300000);
      expect(d.overdue('2026-12-06'), isTrue);
      final done = d.copyWith(payments: [...d.payments, const Entry('2026-12-06', 300000)]);
      expect(done.settled, isTrue);
      expect(done.overdue('2026-12-07'), isFalse);
      expect(Debt.fromSyncJson(done.toSyncJson()).paid, 500000);
    });
  });

  group('Goal', () {
    test('saved, left and per month', () {
      final g = Goal(
        id: 'g1',
        name: 'Xe máy',
        target: 30000000,
        deadline: '2027-06-06',
        deposits: const [Entry('2026-12-06', 6000000)],
        updatedAt: 1,
      );
      expect(g.saved, 6000000);
      expect(g.left, 24000000);
      expect(g.perMonth('2026-12-06'), 4000000);
      expect(Goal.fromSyncJson(g.toSyncJson()).deposits.single.amount, 6000000);
    });
  });
}
