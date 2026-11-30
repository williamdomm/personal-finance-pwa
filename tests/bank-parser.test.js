// Run with: npm test
const test = require('node:test');
const assert = require('node:assert/strict');
const {parse, guessCategory, merchantKey, toNumber} = require('../web/bank-parser.js');

const cases = [
  {
    name: 'Vietcombank SMS (expense)',
    text: 'SD TK 0011004123456 -150,000VND luc 30-11-2026 10:15:30. SD 12,345,678VND. Ref MBVCB.123456.GRAB.CT tu 0011004123456 toi 123 ND: GRAB*A-5XYZ thanh toan',
    expect: {type: 'expense', amount: 150000, balance: 12345678, date: '2026-11-30', noteHas: 'GRAB'}
  },
  {
    name: 'Vietcombank app notification (income, with diacritics)',
    text: 'Biến động số dư\nSố dư TK VCB 0011004123456 +25,000,000 VND lúc 01-12-2026 09:00:01. Số dư 37,345,678 VND. Ref 5123.NGUYEN VAN A chuyen tien luong T11',
    expect: {type: 'income', amount: 25000000, balance: 37345678, date: '2026-12-01'}
  },
  {
    name: 'Techcombank',
    text: 'TK 19031234567890 PS:-85,000VND SD:4,512,300VND ND: HIGHLANDS COFFEE VINCOM',
    expect: {type: 'expense', amount: 85000, balance: 4512300, noteHas: 'HIGHLANDS'}
  },
  {
    name: 'MB Bank',
    text: 'TK 0123456789|GD: +3,000,000VND 30/11/26 14:02 |SD: 9,876,543VND|ND: NGUYEN VAN B chuyen tien',
    expect: {type: 'income', amount: 3000000, balance: 9876543, date: '2026-11-30', noteHas: 'NGUYEN VAN B'}
  },
  {
    name: 'BIDV',
    text: 'TK12345678901 tai BIDV -1,250,000VND vao 18:30 29/11/2026. So du:7,000,000VND. ND: TT tien dien EVN HCM',
    expect: {type: 'expense', amount: 1250000, balance: 7000000, date: '2026-11-29', noteHas: 'EVN'}
  },
  {
    name: 'VPBank',
    text: 'TK 123456789 tai VPB -45,000VND luc 08:12 30/11/26. So du 2,345,000VND. ND: PHUC LONG COFFEE',
    expect: {type: 'expense', amount: 45000, balance: 2345000, noteHas: 'PHUC LONG'}
  },
  {
    name: 'TPBank',
    text: '(TPBank): 30/11/26;10:15 TK: xxxx1234 PS:-320,000VND SD: 5,550,000VND ND: SHOPEE PAY ORDER 123',
    expect: {type: 'expense', amount: 320000, balance: 5550000, noteHas: 'SHOPEE'}
  },
  {
    name: 'ACB (amount after a spaced sign, decimals)',
    text: 'ACB: TK 12345(VND) - 200,000.00 luc 11:20 30/11/2026. So du 3,800,000.00. GD: 123456-GRAB TAXI',
    expect: {type: 'expense', amount: 200000, balance: 3800000}
  },
  {
    name: 'MoMo received (no sign, dot separators, đ)',
    text: 'Nhận tiền thành công\nBạn vừa nhận 500.000đ từ TRAN THI C. Lời nhắn: tra tien an',
    expect: {type: 'income', amount: 500000, noteHas: 'TRAN THI C'}
  },
  {
    name: 'MoMo payment',
    text: 'Thanh toán thành công 129.000đ cho CGV Cinemas',
    expect: {type: 'expense', amount: 129000, noteHas: 'CGV'}
  },
  {
    name: 'Techcombank app style "- VND 50,000"',
    text: 'Tài khoản 1903xxxx890: - VND 50,000 lúc 30/11/2026 12:00. Số dư VND 1,000,000. Nội dung: BAEMIN ORDER',
    expect: {type: 'expense', amount: 50000, balance: 1000000, noteHas: 'BAEMIN'}
  }
];

for (const c of cases) {
  test(c.name, () => {
    const r = parse(c.text, {time: Date.UTC(2026, 10, 30, 3)});
    assert.ok(r, 'should parse');
    assert.equal(r.type, c.expect.type);
    assert.equal(r.amount, c.expect.amount);
    if ('balance' in c.expect) assert.equal(r.balance, c.expect.balance);
    if (c.expect.date) assert.equal(r.date, c.expect.date);
    if (c.expect.noteHas) assert.ok(r.note.includes(c.expect.noteHas), `note "${r.note}" should include ${c.expect.noteHas}`);
  });
}

test('ignores messages without an amount', () => {
  assert.equal(parse('Ma OTP cua ban la 123456. Khong chia se ma nay.'), null);
  assert.equal(parse('Your package 123456789 has shipped'), null);
  assert.equal(parse('Flash sale! Giảm 50.000đ cho đơn từ 0đ'), null);
  assert.equal(parse('Nhập mã GIAM20 để được giảm 20.000đ'), null);
});

test('toNumber', () => {
  assert.equal(toNumber('1,234,567'), 1234567);
  assert.equal(toNumber('1.234.567'), 1234567);
  assert.equal(toNumber('50,000.00'), 50000);
  assert.equal(toNumber('50000'), 50000);
});

test('guessCategory', () => {
  assert.equal(guessCategory('GRAB*A-5XYZ thanh toan', 'expense'), 'c_transport');
  assert.equal(guessCategory('GRABFOOD order', 'expense'), 'c_food');
  assert.equal(guessCategory('HIGHLANDS COFFEE VINCOM', 'expense'), 'c_food');
  assert.equal(guessCategory('TT tien dien EVN HCM', 'expense'), 'c_bills');
  assert.equal(guessCategory('SHOPEE PAY ORDER', 'expense'), 'c_shopping');
  assert.equal(guessCategory('chuyen tien luong T11', 'income'), 'c_salary');
  assert.equal(guessCategory('random text', 'expense'), null);
});

test('merchantKey', () => {
  assert.equal(merchantKey('HIGHLANDS COFFEE VINCOM'), 'HIGHLANDS COFFEE');
  assert.equal(merchantKey('Phúc Long 123'), 'PHUC LONG');
});
