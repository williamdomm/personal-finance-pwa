// Quick-add parser (offline, rule based): "hôm qua ăn phở 45k tiền mặt, cafe 30k" → draft
// transactions. Understands Vietnamese (with or without accents) and simple English.
// Ported from v1 web/quick-parser.js.

import 'bank_parser.dart';
import 'models.dart';
import 'text.dart';

/* ---------- Amounts ---------- */
// 45k · 1k5 · 1tr2 · 2tr500 · 1.5tr · 2 triệu · 200 nghìn · 3 củ · 45.000 · 45,000đ · 120000 · 1,2 tỷ · 45 (→ 45k)
final _amount = RegExp(
  r'(?<![\w.,])(\d+(?:[.,]\d+)*)\s*(k|nghin|ngan|ng|tr|trieu|cu|m|million|ty|ti|b|d|vnd|dong)?(\d{1,3})?(?![\w])',
  caseSensitive: false,
);
const _unit = {
  'k': 1e3, 'nghin': 1e3, 'ngan': 1e3, 'ng': 1e3, //
  'tr': 1e6, 'trieu': 1e6, 'cu': 1e6, 'm': 1e6, 'million': 1e6,
  'ty': 1e9, 'ti': 1e9, 'b': 1e9,
};

/// Converts a number token plus optional unit and tail into VND.
/// `("1", "tr", "2")` → 1 200 000, `("45", "")` → 45 000 (small bare numbers mean thousands).
int amountOf(String num, [String? unit, String? tail]) {
  final u = (unit ?? '').toLowerCase();
  double n;
  if (RegExp(r'^\d{1,3}([.,]\d{3})+$').hasMatch(num)) {
    n = double.parse(num.replaceAll(RegExp('[.,]'), '')); // 45.000 / 1,250,000
  } else {
    n = double.tryParse(num.replaceFirst(',', '.')) ?? double.nan; // 1.5 / 1,2
  }
  if (!n.isFinite || n <= 0) return 0;
  final mult = _unit[u];
  if (mult != null) {
    var v = n * mult;
    if (tail != null && tail.isNotEmpty) v += double.parse('0.$tail') * mult; // 1tr2 → 1.2tr, 1k5 → 1.5k
    return v.round();
  }
  if (n < 1000 && !RegExp('[.,]').hasMatch(num)) return (n * 1000).round(); // "phở 45" → 45k
  return n.round();
}

/* ---------- Dates ---------- */
const _weekday = {
  'chu nhat': 0, 'cn': 0, 'thu 2': 1, 'thu hai': 1, 'thu 3': 2, 'thu ba': 2, 'thu 4': 3, 'thu tu': 3, //
  'thu 5': 4, 'thu nam': 4, 'thu 6': 5, 'thu sau': 5, 'thu 7': 6, 'thu bay': 6,
  'sunday': 0, 'monday': 1, 'tuesday': 2, 'wednesday': 3, 'thursday': 4, 'friday': 5, 'saturday': 6,
};
final _weekdayRe = RegExp('\\b(${_weekday.keys.join('|')})( tuan truoc| last week)?\\b');

String _addDays(String base, int n) {
  final d = parseIsoDate(base);
  return isoDate(DateTime(d.year, d.month, d.day + n));
}

class _Span {
  const _Span(this.start, this.end);
  final int start, end;
}

class _DateHit {
  const _DateHit(this.date, this.span);
  final String date;
  final _Span? span;
}

_DateHit _findDate(String s, String today) {
  _Span sp(RegExpMatch m) => _Span(m.start, m.end);
  RegExpMatch? m;
  if ((m = RegExp(r'\b(hom kia|hqua kia|2 hom truoc|the day before yesterday)\b').firstMatch(s)) != null) {
    return _DateHit(_addDays(today, -2), sp(m!));
  }
  if ((m = RegExp(r'\b(hom qua|hqua|toi qua|sang qua|trua qua|dem qua|yesterday|last night)\b').firstMatch(s)) != null) {
    return _DateHit(_addDays(today, -1), sp(m!));
  }
  if ((m = RegExp(r'\b(hom nay|sang nay|trua nay|chieu nay|toi nay|today|tonight)\b').firstMatch(s)) != null) {
    return _DateHit(today, sp(m!));
  }
  if ((m = RegExp(r'\b(\d+) (hom|ngay) truoc\b|\b(\d+) days? ago\b').firstMatch(s)) != null) {
    return _DateHit(_addDays(today, -int.parse(m![1] ?? m[3]!)), sp(m));
  }
  if ((m = RegExp(r'\b(\d{1,2})[\/\-](\d{1,2})(?:[\/\-](\d{2,4}))?\b').firstMatch(s)) != null) {
    final t = parseIsoDate(today);
    var y = m![3] != null ? int.parse(m[3]!) : t.year;
    if (y < 100) y += 2000;
    final mo = int.parse(m[2]!), day = int.parse(m[1]!);
    var d = DateTime(y, mo, day);
    if (d.month == mo) {
      if (m[3] == null && d.isAfter(t)) d = DateTime(y - 1, mo, day);
      return _DateHit(isoDate(d), sp(m));
    }
  }
  final wd = _weekdayRe.firstMatch(s);
  if (wd != null) {
    final t = parseIsoDate(today);
    var diff = (t.weekday % 7 - _weekday[wd[1]]! + 7) % 7;
    if (wd[2] != null && diff == 0) diff += 7;
    return _DateHit(_addDays(today, -diff), _Span(wd.start, wd.end));
  }
  return _DateHit(today, null);
}

/* ---------- Wallets ---------- */
final _walletWords = <(RegExp, RegExp)>[
  (RegExp(r'\b(tien mat|tm|cash)\b'), RegExp('tien mat|cash')),
  (RegExp(r'\b(momo)\b'), RegExp('momo')),
  (RegExp(r'\b(zalo ?pay|zlp)\b'), RegExp('zalo')),
  (RegExp(r'\b(shopee ?pay|spay)\b'), RegExp('shopee')),
  (
    RegExp(r'\b(ck|chuyen khoan|the|card|bank|ngan hang|atm|banking|qr)\b'),
    RegExp('bank|ngan hang|vcb|vietcombank|techcombank|tcb|mb|bidv|acb|vpb|tpb|agribank|vietinbank'),
  ),
];

String _key(String name) => fold(name).toLowerCase();

({String? id, _Span? span}) _findWallet(String s, List<WalletRef> wallets) {
  // 1) A wallet's own name written in the text.
  for (final w in wallets) {
    final n = _key(w.name).trim();
    if (n.length < 2) continue;
    final i = s.indexOf(n);
    if (i >= 0 &&
        RegExp(r'(^|\W)$').hasMatch(s.substring(0, i)) &&
        RegExp(r'^(\W|$)').hasMatch(s.substring(i + n.length))) {
      return (id: w.id, span: _Span(i, i + n.length));
    }
  }
  // 2) Common words.
  for (final (word, nameRe) in _walletWords) {
    final m = word.firstMatch(s);
    if (m == null) continue;
    final w = wallets.where((x) => nameRe.hasMatch(_key(x.name))).firstOrNull;
    if (w != null) return (id: w.id, span: _Span(m.start, m.end));
  }
  return (id: null, span: null);
}

/* ---------- Type ---------- */
final _income = RegExp(
  r'\b(luong|thuong|duoc cho|duoc tang|nhan|thu nhap|tien lai|lai suat|ban duoc|ban hang|hoan tien|refund|salary|bonus|income|received|got paid|tra no cho toi|no tra)\b',
);
final _withdraw = RegExp(r'\b(rut tien|rut|withdraw)\b');
final _topUp = RegExp(r'\b(nap|nap tien|top ?up)\b');
final _shared = RegExp(r'\b(mot nua|chia|moi nguoi|moi dua|tra ho|tra giup|ung truoc|share|split|half)\b');
final _transfer = RegExp(r'\b(chuyen|nap|top ?up|transfer|move)\b.*\b(sang|qua|vao|to|into)\b');

/* ---------- Categories (more everyday words than bank descriptions) ---------- */
final _cats = <(String, RegExp)>[
  for (final (id, words) in const [
    ('c_food', 'an sang|an trua|an toi|an vat|an uong|an|com|pho|bun|mi|hu tieu|banh mi|banh|xoi|chao|lau|nuong|bia|nhau|cafe|ca phe|coffee|cf|tra sua|tra|nuoc ngot|sinh to|kem|di cho|cho|sieu thi|do an|thuc an|trai cay|hoa qua|grabfood|shopeefood|baemin|kfc|lotteria|pizza|highland|phuc long|starbucks|katinat|lunch|dinner|breakfast|coffee|food|snack|groceries'),
    ('c_transport', 'xang|do xang|grab|be|xanh sm|taxi|xe om|gui xe|ve xe|xe buyt|bus|tau|ve tau|may bay|ve may bay|sua xe|rua xe|thay nhot|cau duong|vetc|epass|parking|fuel|gas|uber'),
    ('c_shopping', 'quan ao|ao|quan|giay|dep|tui|my pham|son|shopee|lazada|tiki|tiktok|mua sam|do dung|dien thoai moi|laptop|tai nghe|shopping|clothes|shoes'),
    ('c_bills', 'tien dien|dien|tien nuoc|nuoc|internet|wifi|mang|cuoc|dien thoai|nap the|truyen hinh|netflix|spotify|youtube|icloud|google one|gas|bill|bills|electricity|water'),
    ('c_health', 'thuoc|kham|benh vien|phong kham|nha khoa|rang|bao hiem|gym|yoga|vitamin|medicine|doctor|hospital|pharmacy'),
    ('c_education', 'hoc phi|hoc|khoa hoc|sach|vo|but|tieng anh|ielts|course|book|tuition|school'),
    ('c_housing', 'tien nha|thue nha|tien phong|phi quan ly|sua nha|rent|chung cu'),
    ('c_entertainment', 'phim|xem phim|cgv|game|karaoke|du lich|khach san|concert|bida|movie|travel|hotel|party'),
    ('c_family', 'bo me|ba me|cho me|cho bo|con|vo|chong|gia dinh|qua|sinh nhat|dam cuoi|dam hieu|mung|bieu|family|gift|wedding'),
    ('c_salary', 'luong|salary|payroll'),
    ('c_bonus', 'thuong|bonus|li xi'),
    ('c_interest', 'tien lai|lai suat|lai|interest'),
  ])
    (id, RegExp('\\b($words)\\b')),
];
const _incomeCats = {'c_salary', 'c_bonus', 'c_interest', 'c_other_income'};

String? _guessCategory(String s, EntryType type, List<CategoryRef> categories) {
  bool exists(String id) => categories.any((c) => c.id == id && c.type == type);
  String? bestId;
  var bestLen = 0;
  for (final (id, re) in _cats) {
    if (_incomeCats.contains(id) != (type == EntryType.income) || !exists(id)) continue;
    var len = 0;
    for (final m in re.allMatches(s)) {
      if (m[0]!.length > len) len = m[0]!.length;
    }
    // Prefer the most specific match ("tra sua" over "tra").
    if (len > 0 && len > bestLen) {
      bestId = id;
      bestLen = len;
    }
  }
  if (bestId != null) return bestId;
  // The user's own category names, e.g. "Pets" when they wrote "pets 200k".
  final own = categories.where((c) => c.type == type && c.name.length > 2 && s.contains(_key(c.name))).firstOrNull;
  if (own != null) return own.id;
  return guessBankCategory(s, type);
}

final _filler = RegExp(
  r'\b(mua|an|uong|het|mat|tra|tra tien|tien|tieu|chi|cho|bang|qua|vao|o|di|voi|duoc|cua|minh|toi|em|anh|la|thi|nhe|nha|for|on|at|with|paid|spent|bought)\b',
);

/// Blanks out the given spans of [original] (same length as the folded text) and tidies it.
String _cleanNote(String original, List<_Span> spans) {
  final units = original.codeUnits.toList();
  for (final sp in spans) {
    for (var i = sp.start; i < sp.end && i < units.length; i++) {
      units[i] = 0x20;
    }
  }
  return String.fromCharCodes(units)
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'^[\s,.;:+\-–]+|[\s,.;:+\-–]+$'), '')
      .trim();
}

class _Segment {
  _Segment(this.item, this.dateFound, this.confident);
  final QuickItem item;
  final bool dateFound;
  final bool confident;
}

class _AmountHit {
  _AmountHit(this.value, this.match, this.strong);
  final int value;
  final RegExpMatch match;
  final bool strong;
}

_Segment? _parseSegment(String orig, QuickContext ctx, String? sharedDate) {
  final s = fold(orig).toLowerCase();
  final spans = <_Span>[];
  final own = _findDate(s, ctx.today);
  final date = sharedDate != null && own.span == null ? sharedDate : own.date;
  final dSpan = own.span;
  if (dSpan != null) spans.add(dSpan);

  // Amount: skip numbers that belong to the date ("thứ 7", "15/11") or a time ("10:30"); prefer ones with a unit.
  final cands = <_AmountHit>[];
  for (final m in _amount.allMatches(s)) {
    if (dSpan != null && m.start < dSpan.end && m.end > dSpan.start) continue;
    if (RegExp(r'[\/:]$').hasMatch(s.substring(0, m.start)) || RegExp(r'^[\/:]\d').hasMatch(s.substring(m.end))) continue;
    final v = amountOf(m[1]!, m[2], m[3]);
    if (v >= 100) {
      final strong = m[2] != null || RegExp(r'[.,]\d{3}').hasMatch(m[1]!) || (num.tryParse(m[1]!) ?? 0) >= 1000;
      cands.add(_AmountHit(v, m, strong));
    }
  }
  if (cands.isEmpty) return null;
  final am = cands.firstWhere((c) => c.strong, orElse: () => cands.first);
  spans.add(_Span(am.match.start, am.match.end));

  // Type and wallets.
  var type = _income.hasMatch(s) ? EntryType.income : EntryType.expense;
  String? walletId;
  var toWalletId = '';
  final w = _findWallet(s, ctx.wallets);
  if (w.span != null) spans.add(w.span!);

  if (_withdraw.hasMatch(s) && !_income.hasMatch(s)) {
    // "rút 2tr" = bank → cash
    final cash = ctx.wallets.where((x) => RegExp('tien mat|cash').hasMatch(_key(x.name))).firstOrNull;
    final from = (w.id != null && w.id != cash?.id) ? w.id : ctx.defaultWallet;
    if (cash != null && cash.id != from) {
      type = EntryType.transfer;
      walletId = from;
      toWalletId = cash.id;
    }
  } else if (_topUp.hasMatch(s) && w.id != null && w.id != ctx.defaultWallet && !RegExp(r'\bnap the\b').hasMatch(s)) {
    type = EntryType.transfer;
    walletId = ctx.defaultWallet;
    toWalletId = w.id!;
  } else if (_transfer.hasMatch(s)) {
    // "chuyển 500k từ bank sang momo"
    final found = <(int, String)>[];
    for (final x in ctx.wallets) {
      final n = _key(x.name);
      final i = s.indexOf(n);
      if (n.length >= 2 && i >= 0) found.add((i, x.id));
    }
    for (final (word, nameRe) in _walletWords) {
      final mm = word.firstMatch(s);
      if (mm == null) continue;
      final x = ctx.wallets.where((y) => nameRe.hasMatch(_key(y.name))).firstOrNull;
      if (x != null && !found.any((f) => f.$2 == x.id)) found.add((mm.start, x.id));
    }
    found.sort((a, b) => a.$1.compareTo(b.$1));
    final ids = <String>[];
    for (final f in found) {
      if (!ids.contains(f.$2)) ids.add(f.$2);
    }
    if (ids.length >= 2) {
      type = EntryType.transfer;
      walletId = ids[0];
      toWalletId = ids[1];
    } else if (ids.length == 1 && ids[0] != ctx.defaultWallet) {
      type = EntryType.transfer;
      walletId = ctx.defaultWallet;
      toWalletId = ids[0];
    }
  }
  walletId ??= w.id ?? ctx.defaultWallet;

  final note = _cleanNote(orig, spans);
  final noteFold = ' ${_key(note)} ';
  final noteKey = noteFold.replaceAll(_filler, ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  var categoryId = '';
  if (type != EntryType.transfer) {
    categoryId = ctx.learn?.call(note, type) ?? _guessCategory(noteFold, type, ctx.categories) ?? '';
  }
  final known = type == EntryType.transfer || categoryId.isNotEmpty;
  return _Segment(
    QuickItem(
      type: type,
      amount: am.value,
      categoryId: categoryId,
      walletId: walletId,
      toWalletId: toWalletId,
      date: date,
      note: note.length > 140 ? note.substring(0, 140) : note,
    ),
    own.span != null,
    // Long or "shared bill" sentences are better handled by AI.
    known && !_shared.hasMatch(s) && cands.length <= 1 && noteKey.split(' ').where((x) => x.isNotEmpty).length <= 4,
  );
}

final _splitter = RegExp(r'\s*(?:[,;\n+]|\s(?:va|và|and|voi lai|với lại)\s)\s*', caseSensitive: false);

/// Parses a quick-add sentence into draft transactions.
QuickResult parseQuickAdd(String text, QuickContext ctx) {
  final original = squeeze(nfc(text));
  if (original.isEmpty) return const QuickResult([], Confidence.low);
  // Split "phở 45k, cafe 30k và gửi xe 5k" into one segment per amount.
  final parts = original.split(_splitter).where((p) => p.isNotEmpty);
  final segs = <String>[];
  for (final p in parts) {
    final hasAmount = _amount.allMatches(fold(p).toLowerCase()).any((m) => amountOf(m[1]!, m[2], m[3]) >= 100);
    if (hasAmount || segs.isEmpty) {
      segs.add(p);
    } else {
      segs[segs.length - 1] += ' $p';
    }
  }
  // A date mentioned once applies to every item ("hôm qua: phở 45k, cafe 30k").
  String? shared;
  final items = <QuickItem>[];
  var confident = true;
  for (final seg in segs) {
    final r = _parseSegment(seg, ctx, shared);
    if (r == null) {
      confident = false;
      continue;
    }
    if (r.dateFound && shared == null) shared = r.item.date;
    items.add(r.item);
    confident = confident && r.confident;
  }
  if (shared != null) {
    for (final i in items) {
      if (i.date == ctx.today) i.date = shared;
    }
  }
  return QuickResult(items, items.isNotEmpty && confident ? Confidence.high : Confidence.low);
}
