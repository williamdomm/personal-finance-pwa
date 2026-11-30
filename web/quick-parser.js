/* =====================================================================
   Quick-add parser (offline, rule based)
   "hôm qua ăn phở 45k tiền mặt, cafe 30k" → draft transactions.
   Understands Vietnamese (with or without accents) and simple English.
   Depends on BankParser (bank-parser.js) for text folding and category keywords.
   ===================================================================== */
(function (root) {
  'use strict';
  const BP = root.BankParser || (typeof require !== 'undefined' ? require('./bank-parser.js') : null);
  const fold = BP.fold;

  /* ---------- Amounts ---------- */
  // 45k · 1k5 · 1tr2 · 2tr500 · 1.5tr · 2 triệu · 200 nghìn · 3 củ · 45.000 · 45,000đ · 120000 · 1,2 tỷ · 45 (→ 45k)
  const AMOUNT = /(?<![\w.,])(\d+(?:[.,]\d+)*)\s*(k|nghin|ngan|ng|tr|trieu|cu|m|million|ty|ti|b|d|vnd|dong)?(\d{1,3})?(?![\w])/gi;
  const UNIT = {k: 1e3, nghin: 1e3, ngan: 1e3, ng: 1e3, tr: 1e6, trieu: 1e6, cu: 1e6, m: 1e6, million: 1e6, ty: 1e9, ti: 1e9, b: 1e9};

  function amountOf(num, unit, tail) {
    unit = (unit || '').toLowerCase();
    let n;
    if (/^\d{1,3}([.,]\d{3})+$/.test(num)) n = Number(num.replace(/[.,]/g, ''));      // 45.000 / 1,250,000
    else n = Number(num.replace(',', '.'));                                            // 1.5 / 1,2
    if (!isFinite(n) || n <= 0) return 0;
    const mult = UNIT[unit];
    if (mult) {
      let v = n * mult;
      if (tail) v += Number('0.' + tail) * mult;                                       // 1tr2 → 1.2tr, 1k5 → 1.5k
      return Math.round(v);
    }
    if (n < 1000 && !/[.,]/.test(num)) return n * 1000;                                // "phở 45" → 45k
    return Math.round(n);
  }

  /* ---------- Dates ---------- */
  const WEEKDAY = {'chu nhat': 0, 'cn': 0, 'thu 2': 1, 'thu hai': 1, 'thu 3': 2, 'thu ba': 2, 'thu 4': 3, 'thu tu': 3,
    'thu 5': 4, 'thu nam': 4, 'thu 6': 5, 'thu sau': 5, 'thu 7': 6, 'thu bay': 6,
    'sunday': 0, 'monday': 1, 'tuesday': 2, 'wednesday': 3, 'thursday': 4, 'friday': 5, 'saturday': 6};
  const iso = d => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
  function addDays(base, n) { const d = new Date(base + 'T00:00:00'); d.setDate(d.getDate() + n); return iso(d); }

  function findDate(s, today) {
    let m;
    if ((m = /\b(hom kia|hqua kia|2 hom truoc|the day before yesterday)\b/.exec(s))) return {date: addDays(today, -2), m};
    if ((m = /\b(hom qua|hqua|toi qua|sang qua|trua qua|dem qua|yesterday|last night)\b/.exec(s))) return {date: addDays(today, -1), m};
    if ((m = /\b(hom nay|sang nay|trua nay|chieu nay|toi nay|today|tonight)\b/.exec(s))) return {date: today, m};
    if ((m = /\b(\d+) (hom|ngay) truoc\b|\b(\d+) days? ago\b/.exec(s))) return {date: addDays(today, -Number(m[1] || m[3])), m};
    if ((m = /\b(\d{1,2})[\/\-](\d{1,2})(?:[\/\-](\d{2,4}))?\b/.exec(s))) {
      const t = new Date(today + 'T00:00:00');
      let y = m[3] ? Number(m[3]) : t.getFullYear(); if (y < 100) y += 2000;
      const d = new Date(y, Number(m[2]) - 1, Number(m[1]));
      if (d.getMonth() === Number(m[2]) - 1) {
        if (!m[3] && d > t) d.setFullYear(y - 1);
        return {date: iso(d), m};
      }
    }
    const wd = new RegExp('\\b(' + Object.keys(WEEKDAY).join('|') + ')( tuan truoc| last week)?\\b').exec(s);
    if (wd) {
      const t = new Date(today + 'T00:00:00');
      let diff = (t.getDay() - WEEKDAY[wd[1]] + 7) % 7;
      if (wd[2]) diff += diff === 0 ? 7 : 0;
      return {date: addDays(today, -diff), m: wd};
    }
    return {date: today, m: null};
  }

  /* ---------- Wallets ---------- */
  const WALLET_WORDS = [
    [/\b(tien mat|tm|cash)\b/, /tien mat|cash/],
    [/\b(momo)\b/, /momo/],
    [/\b(zalo ?pay|zlp)\b/, /zalo/],
    [/\b(shopee ?pay|spay)\b/, /shopee/],
    [/\b(ck|chuyen khoan|the|card|bank|ngan hang|atm|banking|qr)\b/, /bank|ngan hang|vcb|vietcombank|techcombank|tcb|mb|bidv|acb|vpb|tpb|agribank|vietinbank/]
  ];
  function findWallet(s, wallets) {
    // 1) a wallet's own name written in the text
    for (const w of wallets) {
      const n = fold(w.name).toLowerCase().trim();
      if (n.length >= 2) { const i = s.indexOf(n); if (i >= 0 && /(^|\W)$/.test(s.slice(0, i)) && /^(\W|$)/.test(s.slice(i + n.length))) return {id: w.id, m: {index: i, 0: n}}; }
    }
    // 2) common words
    for (const [word, nameRe] of WALLET_WORDS) {
      const m = word.exec(s);
      if (m) { const w = wallets.find(x => nameRe.test(fold(x.name).toLowerCase())); if (w) return {id: w.id, m}; }
    }
    return {id: null, m: null};
  }

  /* ---------- Type ---------- */
  const INCOME = /\b(luong|thuong|duoc cho|duoc tang|nhan|thu nhap|tien lai|lai suat|ban duoc|ban hang|hoan tien|refund|salary|bonus|income|received|got paid|tra no cho toi|no tra)\b/;
  const WITHDRAW = /\b(rut tien|rut|withdraw)\b/;
  const TOPUP = /\b(nap|nap tien|top ?up)\b/;
  const SHARED = /\b(mot nua|chia|moi nguoi|moi dua|tra ho|tra giup|ung truoc|share|split|half)\b/;
  const TRANSFER = /\b(chuyen|nap|top ?up|transfer|move)\b.*\b(sang|qua|vao|to|into)\b/;

  /* ---------- Categories (more everyday words than bank descriptions) ---------- */
  const CATS = [
    ['c_food', 'an sang|an trua|an toi|an vat|an uong|an|com|pho|bun|mi|hu tieu|banh mi|banh|xoi|chao|lau|nuong|bia|nhau|cafe|ca phe|coffee|cf|tra sua|tra|nuoc ngot|sinh to|kem|di cho|cho|sieu thi|do an|thuc an|trai cay|hoa qua|grabfood|shopeefood|baemin|kfc|lotteria|pizza|highland|phuc long|starbucks|katinat|lunch|dinner|breakfast|coffee|food|snack|groceries'],
    ['c_transport', 'xang|do xang|grab|be|xanh sm|taxi|xe om|gui xe|ve xe|xe buyt|bus|tau|ve tau|may bay|ve may bay|sua xe|rua xe|thay nhot|cau duong|vetc|epass|parking|fuel|gas|uber'],
    ['c_shopping', 'quan ao|ao|quan|giay|dep|tui|my pham|son|shopee|lazada|tiki|tiktok|mua sam|do dung|dien thoai moi|laptop|tai nghe|shopping|clothes|shoes'],
    ['c_bills', 'tien dien|dien|tien nuoc|nuoc|internet|wifi|mang|cuoc|dien thoai|nap the|truyen hinh|netflix|spotify|youtube|icloud|google one|gas|bill|bills|electricity|water'],
    ['c_health', 'thuoc|kham|benh vien|phong kham|nha khoa|rang|bao hiem|gym|yoga|vitamin|medicine|doctor|hospital|pharmacy'],
    ['c_education', 'hoc phi|hoc|khoa hoc|sach|vo|but|tieng anh|ielts|course|book|tuition|school'],
    ['c_housing', 'tien nha|thue nha|tien phong|phi quan ly|sua nha|rent|chung cu'],
    ['c_entertainment', 'phim|xem phim|cgv|game|karaoke|du lich|khach san|concert|bida|movie|travel|hotel|party'],
    ['c_family', 'bo me|ba me|cho me|cho bo|con|vo|chong|gia dinh|qua|sinh nhat|dam cuoi|dam hieu|mung|bieu|family|gift|wedding'],
    ['c_salary', 'luong|salary|payroll'],
    ['c_bonus', 'thuong|bonus|li xi'],
    ['c_interest', 'tien lai|lai suat|lai|interest']
  ].map(([id, words]) => [id, new RegExp('\\b(' + words + ')\\b')]);
  const INCOME_CATS = new Set(['c_salary', 'c_bonus', 'c_interest', 'c_other_income']);

  function guessCategory(s, type, categories) {
    const exists = id => categories.some(c => c.id === id && c.type === type);
    let best = null;
    for (const [id, re] of CATS) {
      if (INCOME_CATS.has(id) !== (type === 'income') || !exists(id)) continue;
      const g = new RegExp(re.source, 'g');
      let m, len = 0;
      while ((m = g.exec(s))) { len = Math.max(len, m[0].length); if (!m[0].length) g.lastIndex++; }
      if (len && (!best || len > best.len)) best = {id, len};   // prefer the most specific match ("tra sua" over "tra")
    }
    if (best) return best.id;
    // the user's own category names, e.g. "Pets" when they wrote "pets 200k"
    const own = categories.find(c => c.type === type && c.name.length > 2 && s.includes(fold(c.name).toLowerCase()));
    if (own) return own.id;
    return BP.guessCategory(s, type);
  }

  const FILLER = /\b(mua|an|uong|het|mat|tra|tra tien|tien|tieu|chi|cho|bang|qua|vao|o|di|voi|duoc|cua|minh|toi|em|anh|la|thi|nhe|nha|for|on|at|with|paid|spent|bought)\b/g;

  /** Remove the given spans from the original text (same length as folded text). */
  function cleanNote(original, spans) {
    const chars = [...original];
    spans.forEach(([a, b]) => { for (let i = a; i < b && i < chars.length; i++) chars[i] = ' '; });
    return chars.join('').replace(/\s+/g, ' ').replace(/^[\s,.;:+\-–]+|[\s,.;:+\-–]+$/g, '').trim();
  }

  function parseSegment(orig, ctx, sharedDate) {
    const s = fold(orig).toLowerCase();
    const spans = [];
    const own = findDate(s, ctx.today);
    const dt = sharedDate && !own.m ? sharedDate : own;
    const dSpan = own.m ? [own.m.index, own.m.index + own.m[0].length] : null;
    if (dSpan) spans.push(dSpan);

    // amount: skip numbers that belong to the date ("thứ 7", "15/11") or a time ("10:30"); prefer ones with a unit
    const cands = [];
    AMOUNT.lastIndex = 0;
    let m;
    while ((m = AMOUNT.exec(s))) {
      if (dSpan && m.index < dSpan[1] && m.index + m[0].length > dSpan[0]) continue;
      if (/[\/:]$/.test(s.slice(0, m.index)) || /^[\/:]\d/.test(s.slice(m.index + m[0].length))) continue;
      const v = amountOf(m[1], m[2], m[3]);
      if (v >= 100) cands.push({v, m, strong: !!m[2] || /[.,]\d{3}/.test(m[1]) || Number(m[1]) >= 1000});
    }
    const am = cands.find(c => c.strong) || cands[0];
    if (!am) return null;
    spans.push([am.m.index, am.m.index + am.m[0].length]);

    // type
    let type = INCOME.test(s) ? 'income' : 'expense';
    let walletId = null, toWalletId = '';
    const w = findWallet(s, ctx.wallets);
    if (w.m) spans.push([w.m.index, w.m.index + w.m[0].length]);

    if (WITHDRAW.test(s) && !INCOME.test(s)) {                // "rút 2tr" = bank → cash
      const cash = ctx.wallets.find(x => /tien mat|cash/.test(fold(x.name).toLowerCase()));
      const from = (w.id && w.id !== (cash && cash.id)) ? w.id : ctx.defaultWallet;
      if (cash && from && cash.id !== from) { type = 'transfer'; walletId = from; toWalletId = cash.id; }
    } else if (TOPUP.test(s) && w.id && w.id !== ctx.defaultWallet && !/\bnap the\b/.test(s)) {
      type = 'transfer'; walletId = ctx.defaultWallet; toWalletId = w.id;
    } else if (TRANSFER.test(s)) {                            // "chuyển 500k từ bank sang momo"
      const found = [];
      for (const x of ctx.wallets) { const n = fold(x.name).toLowerCase(); const i = s.indexOf(n); if (n.length >= 2 && i >= 0) found.push([i, x.id]); }
      for (const [word, nameRe] of WALLET_WORDS) { const mm = word.exec(s); if (mm) { const x = ctx.wallets.find(y => nameRe.test(fold(y.name).toLowerCase())); if (x && !found.some(f => f[1] === x.id)) found.push([mm.index, x.id]); } }
      found.sort((a, b) => a[0] - b[0]);
      const ids = [...new Set(found.map(f => f[1]))];
      if (ids.length >= 2) { type = 'transfer'; walletId = ids[0]; toWalletId = ids[1]; }
      else if (ids.length === 1 && ids[0] !== ctx.defaultWallet) { type = 'transfer'; walletId = ctx.defaultWallet; toWalletId = ids[0]; }
    }
    if (!walletId) walletId = w.id || ctx.defaultWallet;

    const note = cleanNote(orig, spans);
    const noteFold = ' ' + fold(note).toLowerCase() + ' ';
    const noteKey = noteFold.replace(FILLER, ' ').replace(/\s+/g, ' ').trim();
    let categoryId = '';
    if (type !== 'transfer') {
      categoryId = (ctx.learn && ctx.learn(note, type)) || guessCategory(noteFold, type, ctx.categories) || '';
    }
    const known = type === 'transfer' || !!categoryId;
    return {
      item: {type, amount: am.v, categoryId, walletId, toWalletId, date: dt.date, note: note.slice(0, 140)},
      dateMatch: own.m ? own : null,
      // long or "shared bill" sentences are better handled by AI
      confident: known && !SHARED.test(s) && cands.length <= 1 && noteKey.split(' ').filter(Boolean).length <= 4
    };
  }

  /**
   * @param {string} text
   * @param {{today:string, wallets:{id,name}[], categories:{id,name,type}[], defaultWallet:string, learn?:(note,type)=>string|null}} ctx
   * @returns {{items: object[], confidence: 'high'|'low'}}
   */
  function parse(text, ctx) {
    const original = String(text || '').normalize('NFC').replace(/\s+/g, ' ').trim();
    if (!original) return {items: [], confidence: 'low'};
    // Split "phở 45k, cafe 30k và gửi xe 5k" into one segment per amount
    const parts = original.split(/\s*(?:[,;\n+]|\s(?:va|và|and|voi lai|với lại)\s)\s*/i).filter(Boolean);
    const segs = [];
    for (const p of parts) {
      AMOUNT.lastIndex = 0;
      const hasAmount = [...fold(p).toLowerCase().matchAll(AMOUNT)].some(m => amountOf(m[1], m[2], m[3]) >= 100);
      if (hasAmount || !segs.length) segs.push(p); else segs[segs.length - 1] += ' ' + p;
    }
    // a date mentioned once applies to every item ("hôm qua: phở 45k, cafe 30k")
    let shared = null;
    const items = [];
    let confident = true;
    for (const seg of segs) {
      const r = parseSegment(seg, ctx, shared);
      if (!r) { confident = false; continue; }
      if (r.dateMatch && !shared) shared = {date: r.item.date, m: null};
      items.push(r.item);
      confident = confident && r.confident;
    }
    if (shared) items.forEach(i => { if (i.date === ctx.today) i.date = shared.date; });
    return {items, confidence: items.length && confident ? 'high' : 'low'};
  }

  const api = {parse, amountOf};
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else root.QuickParser = api;
})(typeof window !== 'undefined' ? window : globalThis);
