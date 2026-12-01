import 'package:test/test.dart';
import 'package:vn_finance_parser/vn_finance_parser.dart';

// Same cases as the v1 tests (tests/bank-parser.test.js).
void main() {
  final received = DateTime(2026, 11, 30, 10);

  final cases = <(String, String, Map<String, Object>)>[
    (
      'Vietcombank SMS (expense)',
      'SD TK 0011004123456 -150,000VND luc 30-11-2026 10:15:30. SD 12,345,678VND. Ref MBVCB.123456.GRAB.CT tu 0011004123456 toi 123 ND: GRAB*A-5XYZ thanh toan',
      {'type': EntryType.expense, 'amount': 150000, 'balance': 12345678, 'date': '2026-11-30', 'noteHas': 'GRAB'},
    ),
    (
      'Vietcombank app notification (income, with diacritics)',
      'Biến động số dư\nSố dư TK VCB 0011004123456 +25,000,000 VND lúc 01-12-2026 09:00:01. Số dư 37,345,678 VND. Ref 5123.NGUYEN VAN A chuyen tien luong T11',
      {'type': EntryType.income, 'amount': 25000000, 'balance': 37345678, 'date': '2026-12-01'},
    ),
    (
      'Techcombank',
      'TK 19031234567890 PS:-85,000VND SD:4,512,300VND ND: HIGHLANDS COFFEE VINCOM',
      {'type': EntryType.expense, 'amount': 85000, 'balance': 4512300, 'noteHas': 'HIGHLANDS'},
    ),
    (
      'MB Bank',
      'TK 0123456789|GD: +3,000,000VND 30/11/26 14:02 |SD: 9,876,543VND|ND: NGUYEN VAN B chuyen tien',
      {'type': EntryType.income, 'amount': 3000000, 'balance': 9876543, 'date': '2026-11-30', 'noteHas': 'NGUYEN VAN B'},
    ),
    (
      'BIDV',
      'TK12345678901 tai BIDV -1,250,000VND vao 18:30 29/11/2026. So du:7,000,000VND. ND: TT tien dien EVN HCM',
      {'type': EntryType.expense, 'amount': 1250000, 'balance': 7000000, 'date': '2026-11-29', 'noteHas': 'EVN'},
    ),
    (
      'VPBank',
      'TK 123456789 tai VPB -45,000VND luc 08:12 30/11/26. So du 2,345,000VND. ND: PHUC LONG COFFEE',
      {'type': EntryType.expense, 'amount': 45000, 'balance': 2345000, 'noteHas': 'PHUC LONG'},
    ),
    (
      'TPBank',
      '(TPBank): 30/11/26;10:15 TK: xxxx1234 PS:-320,000VND SD: 5,550,000VND ND: SHOPEE PAY ORDER 123',
      {'type': EntryType.expense, 'amount': 320000, 'balance': 5550000, 'noteHas': 'SHOPEE'},
    ),
    (
      'ACB (amount after a spaced sign, decimals)',
      'ACB: TK 12345(VND) - 200,000.00 luc 11:20 30/11/2026. So du 3,800,000.00. GD: 123456-GRAB TAXI',
      {'type': EntryType.expense, 'amount': 200000, 'balance': 3800000},
    ),
    (
      'MoMo received (no sign, dot separators, đ)',
      'Nhận tiền thành công\nBạn vừa nhận 500.000đ từ TRAN THI C. Lời nhắn: tra tien an',
      {'type': EntryType.income, 'amount': 500000, 'noteHas': 'TRAN THI C'},
    ),
    (
      'MoMo payment',
      'Thanh toán thành công 129.000đ cho CGV Cinemas',
      {'type': EntryType.expense, 'amount': 129000, 'noteHas': 'CGV'},
    ),
    (
      'Techcombank app style "- VND 50,000"',
      'Tài khoản 1903xxxx890: - VND 50,000 lúc 30/11/2026 12:00. Số dư VND 1,000,000. Nội dung: BAEMIN ORDER',
      {'type': EntryType.expense, 'amount': 50000, 'balance': 1000000, 'noteHas': 'BAEMIN'},
    ),
  ];

  for (final (name, text, exp) in cases) {
    test(name, () {
      final r = parseBankMessage(text, received: received);
      expect(r, isNotNull, reason: 'should parse');
      expect(r!.type, exp['type']);
      expect(r.amount, exp['amount']);
      if (exp.containsKey('balance')) expect(r.balance, exp['balance']);
      if (exp.containsKey('date')) expect(r.date, exp['date']);
      if (exp.containsKey('noteHas')) expect(r.note, contains(exp['noteHas']));
    });
  }

  test('ignores messages without an amount', () {
    expect(parseBankMessage('Ma OTP cua ban la 123456. Khong chia se ma nay.'), isNull);
    expect(parseBankMessage('Your package 123456789 has shipped'), isNull);
    expect(parseBankMessage('Flash sale! Giảm 50.000đ cho đơn từ 0đ'), isNull);
    expect(parseBankMessage('Nhập mã GIAM20 để được giảm 20.000đ'), isNull);
  });

  test('uses the arrival date when the message has none', () {
    expect(parseBankMessage('Thanh toán thành công 129.000đ cho CGV Cinemas', received: received)!.date, '2026-11-30');
  });

  test('toNumber', () {
    expect(toNumber('1,234,567'), 1234567);
    expect(toNumber('1.234.567'), 1234567);
    expect(toNumber('50,000.00'), 50000);
    expect(toNumber('50000'), 50000);
  });

  test('guessBankCategory', () {
    expect(guessBankCategory('GRAB*A-5XYZ thanh toan', EntryType.expense), 'c_transport');
    expect(guessBankCategory('GRABFOOD order', EntryType.expense), 'c_food');
    expect(guessBankCategory('HIGHLANDS COFFEE VINCOM', EntryType.expense), 'c_food');
    expect(guessBankCategory('TT tien dien EVN HCM', EntryType.expense), 'c_bills');
    expect(guessBankCategory('SHOPEE PAY ORDER', EntryType.expense), 'c_shopping');
    expect(guessBankCategory('chuyen tien luong T11', EntryType.income), 'c_salary');
    expect(guessBankCategory('random text', EntryType.expense), isNull);
  });

  test('merchantKey', () {
    expect(merchantKey('HIGHLANDS COFFEE VINCOM'), 'HIGHLANDS COFFEE');
    expect(merchantKey('Phúc Long 123'), 'PHUC LONG');
  });

  test('fold keeps length and removes diacritics', () {
    const s = 'Phở bò Đà Nẵng';
    expect(fold(s), 'Pho bo Da Nang');
    expect(fold(s).length, s.length);
  });

  test('decomposed (NFD) input is normalised', () {
    // "Nhận" written with a combining dot below + circumflex sequence.
    const nfd = 'Nhận tiền thành công\nBạn vừa nhận 500.000đ từ TRAN THI C';
    final r = parseBankMessage(nfd, received: received);
    expect(r?.type, EntryType.income);
    expect(r?.amount, 500000);
  });
}
