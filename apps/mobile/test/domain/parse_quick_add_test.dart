import 'package:flutter_test/flutter_test.dart';
import 'package:personal_finance/domain/models/ledger.dart';
import 'package:personal_finance/domain/models/seed.dart';
import 'package:personal_finance/domain/use_cases/parse_quick_add.dart';

void main() {
  final ledger = Ledger(transactions: const [], wallets: seedWalletRecords(), categories: seedCategoryRecords(), budgets: const []);
  String name(String id) => id;
  // Long and vague on purpose, so the offline parser is not confident.
  const text = 'tối qua đi ăn với nhóm bạn hết một triệu hai, mình trả phần của mình là một phần tư';
  const answer = {
    'items': [
      {'type': 'expense', 'amount': 300000, 'category': 'c_food', 'wallet': 'w_cash', 'date': '2026-12-03', 'note': 'ăn tối'},
    ],
  };

  Future<QuickDrafts> run({String? nano, Future<Object?> Function(Map<String, Object?>)? online, bool ai = true}) =>
      ParseQuickAddUseCase(onDevice: (_) async => nano, online: () => online)(
        text,
        ledger: ledger,
        defaultWallet: 'w_bank',
        aiEnabled: ai,
        displayName: name,
      );

  test('on-device model is used first; the server is not called', () async {
    var called = false;
    final r = await run(
      nano: '{"items":[{"type":"expense","amount":300000,"note":"ăn tối"}]}',
      online: (_) async {
        called = true;
        return answer;
      },
    );
    expect(r.source, ParseSource.onDevice);
    expect(called, isFalse);
  });

  test('the server is asked only when the on-device model gives nothing', () async {
    Map<String, Object?>? sent;
    final r = await run(online: (req) async {
      sent = req;
      return answer;
    });
    expect(r.source, ParseSource.online);
    expect(r.items.single.amount, 300000);
    expect(sent!['text'], text);
    expect(sent!['wallets'], contains('w_bank'));
    expect(sent!.containsKey('amount'), isFalse);
  });

  test('a failing server keeps the offline result and reports the error', () async {
    final r = await run(online: (_) async => throw StateError('quota'));
    expect(r.source, ParseSource.offline);
    expect(r.onlineError, isA<StateError>());
  });

  test('no AI at all when AI is turned off', () async {
    var called = false;
    final r = await run(
      ai: false,
      online: (_) async {
        called = true;
        return answer;
      },
    );
    expect(r.source, ParseSource.offline);
    expect(called, isFalse);
  });
}
