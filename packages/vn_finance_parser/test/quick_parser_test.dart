import 'package:test/test.dart';
import 'package:vn_finance_parser/vn_finance_parser.dart';

// Same cases as the v1 tests (tests/quick-parser.test.js).
void main() {
  final categories = [
    ('c_food', 'Food & Drinks', EntryType.expense), ('c_transport', 'Transport', EntryType.expense),
    ('c_housing', 'Housing', EntryType.expense), ('c_bills', 'Bills', EntryType.expense),
    ('c_shopping', 'Shopping', EntryType.expense), ('c_entertainment', 'Entertainment', EntryType.expense),
    ('c_health', 'Health', EntryType.expense), ('c_education', 'Education', EntryType.expense),
    ('c_family', 'Family', EntryType.expense), ('c_other_expense', 'Other expense', EntryType.expense),
    ('c_salary', 'Salary', EntryType.income), ('c_bonus', 'Bonus', EntryType.income),
    ('c_business', 'Business', EntryType.income), ('c_interest', 'Interest', EntryType.income),
    ('c_other_income', 'Other income', EntryType.income),
  ].map((c) => CategoryRef(id: c.$1, name: c.$2, type: c.$3)).toList();

  final ctx = QuickContext(
    today: '2026-11-30', // Monday
    wallets: const [WalletRef(id: 'w_cash', name: 'Cash'), WalletRef(id: 'w_bank', name: 'Bank'), WalletRef(id: 'w_momo', name: 'MoMo')],
    categories: categories,
    defaultWallet: 'w_bank',
  );

  QuickItem one(String text) {
    final r = parseQuickAdd(text, ctx);
    expect(r.items, hasLength(1), reason: 'one item for "$text"');
    return r.items.single;
  }

  test('amount formats', () {
    expect(amountOf('45', 'k'), 45000);
    expect(amountOf('1', 'tr', '2'), 1200000);
    expect(amountOf('2', 'tr', '500'), 2500000);
    expect(amountOf('1.5', 'tr'), 1500000);
    expect(amountOf('1', 'k', '5'), 1500);
    expect(amountOf('45.000', ''), 45000);
    expect(amountOf('1,250,000', ''), 1250000);
    expect(amountOf('45', ''), 45000);
    expect(amountOf('2', 'trieu'), 2000000);
    expect(amountOf('200', 'nghin'), 200000);
    expect(amountOf('3', 'cu'), 3000000);
  });

  final cases = <(String, Map<String, Object>)>[
    ('phở 45k', {'type': EntryType.expense, 'amount': 45000, 'categoryId': 'c_food', 'walletId': 'w_bank', 'date': '2026-11-30'}),
    ('hôm qua ăn phở 45k tiền mặt', {'amount': 45000, 'categoryId': 'c_food', 'walletId': 'w_cash', 'date': '2026-11-29', 'note': 'ăn phở'}),
    ('grab 32k hôm qua', {'amount': 32000, 'categoryId': 'c_transport', 'date': '2026-11-29'}),
    ('do xang 80k', {'amount': 80000, 'categoryId': 'c_transport'}),
    ('lương 25tr', {'type': EntryType.income, 'amount': 25000000, 'categoryId': 'c_salary'}),
    ('thưởng tết 5 triệu', {'type': EntryType.income, 'amount': 5000000, 'categoryId': 'c_bonus'}),
    ('tiền điện 1tr2', {'amount': 1200000, 'categoryId': 'c_bills'}),
    ('tien nha 5tr5', {'amount': 5500000, 'categoryId': 'c_housing'}),
    ('mua áo 350k shopee', {'amount': 350000, 'categoryId': 'c_shopping'}),
    ('cafe highland 59k momo', {'amount': 59000, 'categoryId': 'c_food', 'walletId': 'w_momo'}),
    ('xem phim 120.000đ', {'amount': 120000, 'categoryId': 'c_entertainment'}),
    ('khám răng 600 nghìn', {'amount': 600000, 'categoryId': 'c_health'}),
    ('học phí 3 củ', {'amount': 3000000, 'categoryId': 'c_education'}),
    ('biếu bố mẹ 2tr', {'amount': 2000000, 'categoryId': 'c_family'}),
    ('thứ 7 đi nhậu 450k', {'amount': 450000, 'categoryId': 'c_food', 'date': '2026-11-28'}),
    ('15/11 tiền nước 120k', {'amount': 120000, 'categoryId': 'c_bills', 'date': '2026-11-15'}),
    ('rút 2tr', {'type': EntryType.transfer, 'amount': 2000000, 'walletId': 'w_bank', 'toWalletId': 'w_cash'}),
    ('chuyển 500k từ bank sang momo', {'type': EntryType.transfer, 'amount': 500000, 'walletId': 'w_bank', 'toWalletId': 'w_momo'}),
    ('nạp momo 300k', {'type': EntryType.transfer, 'amount': 300000, 'walletId': 'w_bank', 'toWalletId': 'w_momo'}),
    ('lunch 85k yesterday', {'amount': 85000, 'categoryId': 'c_food', 'date': '2026-11-29'}),
    ('coffee 45k cash', {'amount': 45000, 'categoryId': 'c_food', 'walletId': 'w_cash', 'date': '2026-11-30'}),
    ('pho 45', {'amount': 45000, 'categoryId': 'c_food'}),
  ];

  Object? field(QuickItem i, String k) => switch (k) {
        'type' => i.type,
        'amount' => i.amount,
        'categoryId' => i.categoryId,
        'walletId' => i.walletId,
        'toWalletId' => i.toWalletId,
        'date' => i.date,
        'note' => i.note,
        _ => throw ArgumentError(k),
      };

  for (final (text, exp) in cases) {
    test(text, () {
      final r = one(text);
      exp.forEach((k, v) => expect(field(r, k), v, reason: '$k for "$text"'));
    });
  }

  test('several items in one sentence share the date', () {
    final r = parseQuickAdd('hôm qua phở 45k, cafe 30k và gửi xe 5k', ctx);
    expect(r.items, hasLength(3));
    expect(r.items.map((i) => i.amount), [45000, 30000, 5000]);
    expect(r.items.map((i) => i.categoryId), ['c_food', 'c_food', 'c_transport']);
    expect(r.items.every((i) => i.date == '2026-11-29'), isTrue);
    expect(r.confidence, Confidence.high);
  });

  test('learned category from history wins', () {
    final learning = QuickContext(
      today: ctx.today,
      wallets: ctx.wallets,
      categories: ctx.categories,
      defaultWallet: ctx.defaultWallet,
      learn: (note, type) => note.contains('mèo') ? 'c_family' : null,
    );
    expect(parseQuickAdd('mèo 200k', learning).items.first.categoryId, 'c_family');
  });

  test('unknown / complex sentences are low confidence', () {
    expect(parseQuickAdd('linh tinh 200k', ctx).confidence, Confidence.low);
    expect(parseQuickAdd('tối qua đi lẩu với 3 đứa bạn hết 650k mình trả một nửa', ctx).confidence, Confidence.low);
    expect(parseQuickAdd('hello', ctx).items, isEmpty);
  });
}
