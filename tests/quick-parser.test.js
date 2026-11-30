const test = require('node:test');
const assert = require('node:assert/strict');
globalThis.BankParser = require('../web/bank-parser.js');
const {parse, amountOf} = require('../web/quick-parser.js');

const CATS = [
  ['c_food', 'Food & Drinks', 'expense'], ['c_transport', 'Transport', 'expense'], ['c_housing', 'Housing', 'expense'],
  ['c_bills', 'Bills', 'expense'], ['c_shopping', 'Shopping', 'expense'], ['c_entertainment', 'Entertainment', 'expense'],
  ['c_health', 'Health', 'expense'], ['c_education', 'Education', 'expense'], ['c_family', 'Family', 'expense'],
  ['c_other_expense', 'Other expense', 'expense'], ['c_salary', 'Salary', 'income'], ['c_bonus', 'Bonus', 'income'],
  ['c_business', 'Business', 'income'], ['c_interest', 'Interest', 'income'], ['c_other_income', 'Other income', 'income']
].map(([id, name, type]) => ({id, name, type}));
const ctx = {
  today: '2026-11-30', // Monday
  wallets: [{id: 'w_cash', name: 'Cash'}, {id: 'w_bank', name: 'Bank'}, {id: 'w_momo', name: 'MoMo'}],
  categories: CATS,
  defaultWallet: 'w_bank'
};
const one = (text) => { const r = parse(text, ctx); assert.equal(r.items.length, 1, `one item for "${text}"`); return {...r.items[0], confidence: r.confidence}; };

test('amount formats', () => {
  assert.equal(amountOf('45', 'k'), 45000);
  assert.equal(amountOf('1', 'tr', '2'), 1200000);
  assert.equal(amountOf('2', 'tr', '500'), 2500000);
  assert.equal(amountOf('1.5', 'tr'), 1500000);
  assert.equal(amountOf('1', 'k', '5'), 1500);
  assert.equal(amountOf('45.000', ''), 45000);
  assert.equal(amountOf('1,250,000', ''), 1250000);
  assert.equal(amountOf('45', ''), 45000);
  assert.equal(amountOf('2', 'trieu'), 2000000);
  assert.equal(amountOf('200', 'nghin'), 200000);
  assert.equal(amountOf('3', 'cu'), 3000000);
});

const cases = [
  ['phở 45k', {type: 'expense', amount: 45000, categoryId: 'c_food', walletId: 'w_bank', date: '2026-11-30'}],
  ['hôm qua ăn phở 45k tiền mặt', {amount: 45000, categoryId: 'c_food', walletId: 'w_cash', date: '2026-11-29', note: 'ăn phở'}],
  ['grab 32k hôm qua', {amount: 32000, categoryId: 'c_transport', date: '2026-11-29'}],
  ['do xang 80k', {amount: 80000, categoryId: 'c_transport'}],
  ['lương 25tr', {type: 'income', amount: 25000000, categoryId: 'c_salary'}],
  ['thưởng tết 5 triệu', {type: 'income', amount: 5000000, categoryId: 'c_bonus'}],
  ['tiền điện 1tr2', {amount: 1200000, categoryId: 'c_bills'}],
  ['tien nha 5tr5', {amount: 5500000, categoryId: 'c_housing'}],
  ['mua áo 350k shopee', {amount: 350000, categoryId: 'c_shopping'}],
  ['cafe highland 59k momo', {amount: 59000, categoryId: 'c_food', walletId: 'w_momo'}],
  ['xem phim 120.000đ', {amount: 120000, categoryId: 'c_entertainment'}],
  ['khám răng 600 nghìn', {amount: 600000, categoryId: 'c_health'}],
  ['học phí 3 củ', {amount: 3000000, categoryId: 'c_education'}],
  ['biếu bố mẹ 2tr', {amount: 2000000, categoryId: 'c_family'}],
  ['thứ 7 đi nhậu 450k', {amount: 450000, categoryId: 'c_food', date: '2026-11-28'}],
  ['15/11 tiền nước 120k', {amount: 120000, categoryId: 'c_bills', date: '2026-11-15'}],
  ['rút 2tr', {type: 'transfer', amount: 2000000, walletId: 'w_bank', toWalletId: 'w_cash'}],
  ['chuyển 500k từ bank sang momo', {type: 'transfer', amount: 500000, walletId: 'w_bank', toWalletId: 'w_momo'}],
  ['nạp momo 300k', {type: 'transfer', amount: 300000, walletId: 'w_bank', toWalletId: 'w_momo'}],
  ['lunch 85k yesterday', {amount: 85000, categoryId: 'c_food', date: '2026-11-29'}],
  ['pho 45', {amount: 45000, categoryId: 'c_food'}]
];
for (const [text, exp] of cases) {
  test(text, () => {
    const r = one(text);
    for (const [k, v] of Object.entries(exp)) assert.equal(r[k], v, `${k} for "${text}"`);
  });
}

test('several items in one sentence share the date', () => {
  const r = parse('hôm qua phở 45k, cafe 30k và gửi xe 5k', ctx);
  assert.equal(r.items.length, 3);
  assert.deepEqual(r.items.map(i => i.amount), [45000, 30000, 5000]);
  assert.deepEqual(r.items.map(i => i.categoryId), ['c_food', 'c_food', 'c_transport']);
  assert.ok(r.items.every(i => i.date === '2026-11-29'));
  assert.equal(r.confidence, 'high');
});

test('learned category from history wins', () => {
  const r = parse('mèo 200k', {...ctx, learn: (note) => /mèo/.test(note) ? 'c_family' : null});
  assert.equal(r.items[0].categoryId, 'c_family');
});

test('unknown / complex sentences are low confidence', () => {
  assert.equal(parse('linh tinh 200k', ctx).confidence, 'low');
  assert.equal(parse('tối qua đi lẩu với 3 đứa bạn hết 650k mình trả một nửa', ctx).confidence, 'low');
  assert.equal(parse('hello', ctx).items.length, 0);
});
