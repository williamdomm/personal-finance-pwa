/* =====================================================================
   Bank message parser
   Turns a bank / e-wallet notification or SMS (mostly Vietnamese formats)
   into a draft transaction: { type, amount, note, date, balance }.
   Runs fully offline. Works in the browser (window.BankParser) and Node (tests).
   ===================================================================== */
(function (root) {
  'use strict';

  /** Remove Vietnamese diacritics while keeping string length (so indexes map back to the original). */
  function fold(s) {
    let out = '';
    for (const ch of s) {
      if (ch === 'đ') { out += 'd'; continue; }
      if (ch === 'Đ') { out += 'D'; continue; }
      const base = ch.normalize('NFD').replace(/[̀-ͯ]/g, '');
      out += base.length === 1 ? base : ch;
    }
    return out;
  }

  /** "1,234,567" | "1.234.567" | "50,000.00" | "50000" → 1234567 / 50000 */
  function toNumber(raw) {
    const s = raw.replace(/\s/g, '');
    let m = s.match(/^(\d{1,3}(?:[.,]\d{3})+)(?:[.,]\d{1,2})?$/);
    if (m) return Number(m[1].replace(/[.,]/g, ''));
    m = s.match(/^(\d+)(?:[.,]\d{1,2})?$/);
    if (m) return Number(m[1]);
    return Number(s.replace(/\D/g, '')) || 0;
  }

  const MONEY = /([+-])?[ \t]*(vnd|vnđ)?[ \t]*(\d{1,3}(?:[.,]\d{3})+(?:[.,]\d{1,2})?|\d+(?:[.,]\d{1,2})?)(?:[ \t]*(vnd|vnđ|đ|d)\b|(?=đ))?/gi;
  const BALANCE_BEFORE = /(?:\bsd|so du(?: kha dung| cuoi| hien tai)?|balance|sdc|so du tk)\s*[:=]?\s*$/i;
  const INCOME_WORDS = /(\bnhan\b|da nhan|ghi co|\bcong\b|credit|received|hoan tien|refund|\btien vao\b|\bnhan tien\b)/i;
  const EXPENSE_WORDS = /(thanh toan|chuyen tien|chuyen khoan|\btru\b|\brut\b|ghi no|debit|payment|\bpaid\b|\bmua\b|\btien ra\b)/i;
  const NOTE_START = /(?:\bND|\bN\/D|noi dung|description|remark|\bmo ta|\bnoi dung ck|loi nhan|\bmessage)\s*[:：-]\s*/i;
  const COUNTERPART = /(?:\bcho\b|\btu\b|\bden\b|\bto\b|\bfrom\b|\bat\b)\s+([^.\n|;]{2,60})/i;
  // Words that indicate a real account movement (so promotions such as "Giam 50.000d" are ignored)
  const MOVEMENT = /(so du|\bsd\b|\btk\b|tai khoan|giao dich|\bps\b|\bgd\b|nhan tien|da nhan|vua nhan|thanh toan|chuyen tien|chuyen khoan|bien dong|ghi no|ghi co|\bdebit|\bcredit|received|\bpaid\b)/i;
  const NOTE_STOP = /(\.\s*(?:SD|So du|Ref|Ma GD)\b|\|\s*SD|\s+SD\s*[:]|\s+So du\b|\s+Ref\b)/i;

  function findDate(plain) {
    const m = plain.match(/\b(\d{1,2})[\/\-.](\d{1,2})[\/\-.](\d{2,4})\b/);
    if (!m) return null;
    let [, d, mo, y] = m.map(Number);
    if (y < 100) y += 2000;
    if (mo < 1 || mo > 12 || d < 1 || d > 31 || y < 2000 || y > 2100) return null;
    return `${y}-${String(mo).padStart(2, '0')}-${String(d).padStart(2, '0')}`;
  }

  function isoDate(ms) {
    const d = ms ? new Date(ms) : new Date();
    return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
  }

  /**
   * @param {string} text  Notification title + body, or SMS text
   * @param {{time?: number}} [opts]  time = when the notification arrived (ms)
   * @returns {{type:'income'|'expense', amount:number, note:string, date:string, balance:number|null}|null}
   */
  function parse(text, opts = {}) {
    if (!text || typeof text !== 'string') return null;
    const original = text.normalize('NFC').replace(/\s+/g, ' ').trim();
    const plain = fold(original);

    // 1) Collect money-looking tokens
    const cands = [];
    let m;
    MONEY.lastIndex = 0;
    while ((m = MONEY.exec(plain))) {
      const [all, sign, curBefore, num, curAfter] = m;
      const hasSep = /[.,]\d{3}/.test(num);
      const hasCur = !!(curBefore || curAfter) || plain[m.index + all.length] === 'đ';
      if (!hasSep && !hasCur) continue;            // account numbers, dates, times…
      const amount = toNumber(num);
      if (!amount || amount < 100) continue;
      // a "-" glued to a previous number is a date/range separator, not a sign
      const before = plain.slice(Math.max(0, m.index - 30), m.index);
      const realSign = sign && !/\d$/.test(before) ? sign : null;
      const isBalance = BALANCE_BEFORE.test(before);
      cands.push({amount, sign: realSign, isBalance, index: m.index});
    }
    const tx = cands.filter(c => !c.isBalance);
    if (!tx.length) return null;
    const pick = tx.find(c => c.sign) || tx[0];
    if (!pick.sign && !MOVEMENT.test(plain)) return null;
    const balanceTok = cands.find(c => c.isBalance);

    // 2) Direction
    let type;
    if (pick.sign === '+') type = 'income';
    else if (pick.sign === '-') type = 'expense';
    else if (INCOME_WORDS.test(plain) && !EXPENSE_WORDS.test(plain)) type = 'income';
    else type = 'expense';

    // 3) Description
    let note = '';
    const ns = plain.match(NOTE_START);
    if (ns) {
      const start = ns.index + ns[0].length;
      let rest = original.slice(start);
      const stop = fold(rest).search(NOTE_STOP);
      if (stop > 0) rest = rest.slice(0, stop);
      note = rest;
      // e-wallets: "… nhan 500.000d tu TRAN THI C. Loi nhan: tra tien an" → "TRAN THI C – tra tien an"
      if (/loi nhan|message/i.test(ns[0])) {
        const cp = plain.slice(0, ns.index).match(COUNTERPART);
        if (cp) note = original.substr(cp.index + cp[0].length - cp[1].length, cp[1].length).trim() + ' – ' + note;
      }
    }
    if (!note) { // no "ND:" field → use the counterpart, e.g. "… cho CGV Cinemas" / "… tu TRAN THI C"
      const cp = plain.match(COUNTERPART);
      if (cp) note = original.substr(cp.index + cp[0].length - cp[1].length, cp[1].length);
    }
    note = note.replace(/\s+/g, ' ').replace(/[.;|,\s]+$/, '').trim().slice(0, 140);

    return {
      type,
      amount: pick.amount,
      note,
      date: findDate(plain) || isoDate(opts.time),
      balance: balanceTok ? balanceTok.amount : null
    };
  }

  /* ---------- Category guess from the description ---------- */
  const KEYWORDS = [
    ['c_food', ['grabfood', 'shopeefood', 'baemin', 'highland', 'phuc long', 'starbucks', 'katinat', 'cafe', 'coffee', 'ca phe', 'tra sua', 'kfc', 'lotteria', 'mcdonald', 'jollibee', 'pizza', 'pho', 'bun', 'banh mi', 'an trua', 'an sang', 'an toi', 'nha hang', 'restaurant', 'com tam']],
    ['c_transport', ['grab', 'be group', 'xanh sm', 'gsm', 'gojek', 'taxi', 'xang', 'petrolimex', 'gui xe', 'vetc', 'epass', 'parking', 'vietjet', 'vietnam airlines', 'bamboo']],
    ['c_shopping', ['shopee', 'lazada', 'tiki', 'tiktok', 'sendo', 'uniqlo', 'winmart', 'bach hoa xanh', 'coopmart', 'co.opmart', 'aeon', 'lotte mart', 'circle k', 'gs25', '7-eleven', 'familymart', 'dien may xanh', 'the gioi di dong', 'fpt shop']],
    ['c_bills', ['evn', 'tien dien', 'dien luc', 'tien nuoc', 'cap nuoc', 'vnpt', 'viettel', 'mobifone', 'vinaphone', 'fpt telecom', 'internet', 'cuoc', 'netflix', 'spotify', 'youtube', 'icloud', 'apple.com', 'google']],
    ['c_health', ['nha thuoc', 'pharmacity', 'long chau', 'an khang', 'benh vien', 'phong kham', 'nha khoa', 'bao hiem']],
    ['c_education', ['hoc phi', 'khoa hoc', 'fahasa', 'sach', 'udemy', 'coursera']],
    ['c_housing', ['tien nha', 'thue nha', 'tien phong', 'phi quan ly', 'chung cu']],
    ['c_entertainment', ['cgv', 'lotte cinema', 'galaxy cinema', 'bhd', 'steam', 'playstation', 'game']],
    ['c_salary', ['luong', 'salary', 'payroll']],
    ['c_bonus', ['thuong', 'bonus']],
    ['c_interest', ['tien lai', 'lai tiet kiem', 'interest']]
  ];

  function guessCategory(note, type) {
    const s = ' ' + fold(String(note || '')).toLowerCase() + ' ';
    for (const [id, words] of KEYWORDS) {
      const incomeCat = id === 'c_salary' || id === 'c_bonus' || id === 'c_interest';
      if ((type === 'income') !== incomeCat) continue;
      if (words.some(w => new RegExp('(^|[^a-z0-9])' + w.replace(/[.*+?^${}()|[\]\\]/g, '\\$&') + '([^a-z0-9]|$)').test(s))) return id;
    }
    return null;
  }

  /** A short key that identifies the merchant/description, used to learn from past choices. */
  function merchantKey(note) {
    return fold(String(note || '')).toUpperCase().replace(/[^A-Z0-9 ]/g, ' ').split(/\s+/).filter(w => w.length > 1 && !/^\d+$/.test(w)).slice(0, 2).join(' ');
  }

  const api = {parse, guessCategory, merchantKey, fold, toNumber};
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else root.BankParser = api;
})(typeof window !== 'undefined' ? window : globalThis);
