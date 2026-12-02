// Bank message parser: turns a bank / e-wallet notification or SMS (mostly Vietnamese
// formats) into a draft transaction. Fully offline. Ported from v1 web/bank-parser.js.

import 'models.dart';
import 'text.dart';

/// `"1,234,567"` | `"1.234.567"` | `"50,000.00"` | `"50000"` → 1234567 / 50000.
int toNumber(String raw) {
  final s = raw.replaceAll(RegExp(r'\s'), '');
  var m = RegExp(r'^(\d{1,3}(?:[.,]\d{3})+)(?:[.,]\d{1,2})?$').firstMatch(s);
  if (m != null) return int.parse(m[1]!.replaceAll(RegExp('[.,]'), ''));
  m = RegExp(r'^(\d+)(?:[.,]\d{1,2})?$').firstMatch(s);
  if (m != null) return int.parse(m[1]!);
  return int.tryParse(s.replaceAll(RegExp(r'\D'), '')) ?? 0;
}

final _money = RegExp(
  r'([+-])?[ \t]*(vnd|vnđ)?[ \t]*(\d{1,3}(?:[.,]\d{3})+(?:[.,]\d{1,2})?|\d+(?:[.,]\d{1,2})?)(?:[ \t]*(vnd|vnđ|đ|d)\b|(?=đ))?',
  caseSensitive: false,
);
final _balanceBefore = RegExp(r'(?:\bsd|so du(?: kha dung| cuoi| hien tai)?|balance|sdc|so du tk)\s*[:=]?\s*$', caseSensitive: false);
final _incomeWords = RegExp(r'(\bnhan\b|da nhan|ghi co|\bcong\b|credit|received|hoan tien|refund|\btien vao\b|\bnhan tien\b)', caseSensitive: false);
final _expenseWords = RegExp(r'(thanh toan|chuyen tien|chuyen khoan|\btru\b|\brut\b|ghi no|debit|payment|\bpaid\b|\bmua\b|\btien ra\b)', caseSensitive: false);
final _noteStart = RegExp(r'(?:\bND|\bN\/D|noi dung|description|remark|\bmo ta|\bnoi dung ck|loi nhan|\bmessage)\s*[:：-]\s*', caseSensitive: false);
final _counterpart = RegExp(r'(?:\bcho\b|\btu\b|\bden\b|\bto\b|\bfrom\b|\bat\b)\s+([^.\n|;]{2,60})', caseSensitive: false);
// Words that indicate a real account movement (so promotions such as "Giam 50.000d" are ignored).
final _movement = RegExp(
  r'(so du|\bsd\b|\btk\b|tai khoan|giao dich|\bps\b|\bgd\b|nhan tien|da nhan|vua nhan|thanh toan|chuyen tien|chuyen khoan|bien dong|ghi no|ghi co|\bdebit|\bcredit|received|\bpaid\b)',
  caseSensitive: false,
);
final _noteStop = RegExp(r'(\.\s*(?:SD|So du|Ref|Ma GD)\b|\|\s*SD|\s+SD\s*[:]|\s+So du\b|\s+Ref\b)', caseSensitive: false);

String? _findDate(String plain) {
  final m = RegExp(r'\b(\d{1,2})[\/\-.](\d{1,2})[\/\-.](\d{2,4})\b').firstMatch(plain);
  if (m == null) return null;
  final d = int.parse(m[1]!), mo = int.parse(m[2]!);
  var y = int.parse(m[3]!);
  if (y < 100) y += 2000;
  if (mo < 1 || mo > 12 || d < 1 || d > 31 || y < 2000 || y > 2100) return null;
  return '$y-${mo.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
}

class _Candidate {
  _Candidate(this.amount, this.sign, this.isBalance);
  final int amount;
  final String? sign;
  final bool isBalance;
}

/// Parses a notification (title + body) or SMS. [received] = when it arrived (date fallback).
/// Returns null when the text is not an account movement.
BankMessage? parseBankMessage(String text, {DateTime? received}) {
  if (text.trim().isEmpty) return null;
  final original = squeeze(nfc(text));
  final plain = fold(original);

  // 1) Collect money-looking tokens.
  final cands = <_Candidate>[];
  for (final m in _money.allMatches(plain)) {
    final all = m[0]!;
    final sign = m[1], curBefore = m[2], num = m[3]!, curAfter = m[4];
    final hasSep = RegExp(r'[.,]\d{3}').hasMatch(num);
    final end = m.start + all.length;
    final hasCur = curBefore != null || curAfter != null || (end < plain.length && plain[end] == 'đ');
    if (!hasSep && !hasCur) continue; // account numbers, dates, times…
    final amount = toNumber(num);
    if (amount < 100) continue;
    // A "-" glued to a previous number is a date / range separator, not a sign.
    final before = plain.substring(m.start - 30 < 0 ? 0 : m.start - 30, m.start);
    final realSign = sign != null && !RegExp(r'\d$').hasMatch(before) ? sign : null;
    cands.add(_Candidate(amount, realSign, _balanceBefore.hasMatch(before)));
  }
  final tx = cands.where((c) => !c.isBalance).toList();
  if (tx.isEmpty) return null;
  final pick = tx.firstWhere((c) => c.sign != null, orElse: () => tx.first);
  if (pick.sign == null && !_movement.hasMatch(plain)) return null;
  final balanceTok = cands.where((c) => c.isBalance).firstOrNull;

  // 2) Direction.
  final EntryType type;
  if (pick.sign == '+') {
    type = EntryType.income;
  } else if (pick.sign == '-') {
    type = EntryType.expense;
  } else if (_incomeWords.hasMatch(plain) && !_expenseWords.hasMatch(plain)) {
    type = EntryType.income;
  } else {
    type = EntryType.expense;
  }

  // 3) Description.
  var note = '';
  final ns = _noteStart.firstMatch(plain);
  if (ns != null) {
    var rest = original.substring(ns.end);
    final stop = _noteStop.firstMatch(fold(rest))?.start ?? -1;
    if (stop > 0) rest = rest.substring(0, stop);
    note = rest;
    // e-wallets: "… nhan 500.000d tu TRAN THI C. Loi nhan: tra tien an" → "TRAN THI C – tra tien an"
    if (RegExp('loi nhan|message', caseSensitive: false).hasMatch(ns[0]!)) {
      final cp = _counterpart.firstMatch(plain.substring(0, ns.start));
      if (cp != null) note = '${original.substring(cp.end - cp[1]!.length, cp.end).trim()} – $note';
    }
  }
  if (note.isEmpty) {
    // No "ND:" field → use the counterpart, e.g. "… cho CGV Cinemas" / "… tu TRAN THI C".
    final cp = _counterpart.firstMatch(plain);
    if (cp != null) note = original.substring(cp.end - cp[1]!.length, cp.end);
  }
  note = note.replaceAll(RegExp(r'\s+'), ' ').replaceAll(RegExp(r'[.;|,\s]+$'), '').trim();
  if (note.length > 140) note = note.substring(0, 140);

  return BankMessage(
    type: type,
    amount: pick.amount,
    note: note,
    date: _findDate(plain) ?? isoDate(received ?? DateTime.now()),
    balance: balanceTok?.amount,
  );
}

/* ---------- Category guess from a bank description ---------- */

const _keywords = <(String, List<String>)>[
  ('c_food', ['grabfood', 'shopeefood', 'baemin', 'highland', 'phuc long', 'starbucks', 'katinat', 'cafe', 'coffee', 'ca phe', 'tra sua', 'kfc', 'lotteria', 'mcdonald', 'jollibee', 'pizza', 'pho', 'bun', 'banh mi', 'an trua', 'an sang', 'an toi', 'nha hang', 'restaurant', 'com tam']),
  ('c_transport', ['grab', 'be group', 'xanh sm', 'gsm', 'gojek', 'taxi', 'xang', 'petrolimex', 'gui xe', 'vetc', 'epass', 'parking', 'vietjet', 'vietnam airlines', 'bamboo']),
  ('c_shopping', ['shopee', 'lazada', 'tiki', 'tiktok', 'sendo', 'uniqlo', 'winmart', 'bach hoa xanh', 'coopmart', 'co.opmart', 'aeon', 'lotte mart', 'circle k', 'gs25', '7-eleven', 'familymart', 'dien may xanh', 'the gioi di dong', 'fpt shop']),
  ('c_bills', ['evn', 'tien dien', 'dien luc', 'tien nuoc', 'cap nuoc', 'vnpt', 'viettel', 'mobifone', 'vinaphone', 'fpt telecom', 'internet', 'cuoc', 'netflix', 'spotify', 'youtube', 'icloud', 'apple.com', 'google']),
  ('c_health', ['nha thuoc', 'pharmacity', 'long chau', 'an khang', 'benh vien', 'phong kham', 'nha khoa', 'bao hiem']),
  ('c_education', ['hoc phi', 'khoa hoc', 'fahasa', 'sach', 'udemy', 'coursera']),
  ('c_housing', ['tien nha', 'thue nha', 'tien phong', 'phi quan ly', 'chung cu']),
  ('c_entertainment', ['cgv', 'lotte cinema', 'galaxy cinema', 'bhd', 'steam', 'playstation', 'game']),
  ('c_salary', ['luong', 'salary', 'payroll']),
  ('c_bonus', ['thuong', 'bonus']),
  ('c_interest', ['tien lai', 'lai tiet kiem', 'interest']),
];
const _incomeCategoryIds = {'c_salary', 'c_bonus', 'c_interest'};

final _keywordPatterns = [
  for (final (id, words) in _keywords)
    (id, [for (final w in words) RegExp('(^|[^a-z0-9])${escapeRegExp(w)}([^a-z0-9]|\$)')]),
];

/// Guesses a seed category id from a bank description, or null.
String? guessBankCategory(String note, EntryType type) {
  final s = ' ${fold(note).toLowerCase()} ';
  for (final (id, patterns) in _keywordPatterns) {
    if ((type == EntryType.income) != _incomeCategoryIds.contains(id)) continue;
    if (patterns.any((p) => p.hasMatch(s))) return id;
  }
  return null;
}

/// A short key identifying the merchant / description, used to learn from past choices.
/// `"Phúc Long 123"` → `"PHUC LONG"`.
String merchantKey(String note) => fold(note)
    .toUpperCase()
    .replaceAll(RegExp('[^A-Z0-9 ]'), ' ')
    .split(RegExp(r'\s+'))
    .where((w) => w.length > 1 && !RegExp(r'^\d+$').hasMatch(w))
    .take(2)
    .join(' ');
