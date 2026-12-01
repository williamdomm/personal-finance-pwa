'use strict';
/* =====================================================================
   PERSONAL FINANCE – offline-first PWA
   - All data lives in IndexedDB on the device → works 100% without internet.
   - Every change is flagged "_dirty" and pushed to Google Sheets when online.
   - Devices are merged by updatedAt (last write wins).
   - UI in English / Vietnamese (i18n.js), light / dark / auto theme.
   ===================================================================== */

const TABLES = ['transactions', 'wallets', 'categories', 'budgets'];
const EMOJIS = '🍜 ☕ 🍺 🛒 🛵 🚗 ⛽ 🏠 💡 📱 🌐 🛍️ 👕 💄 🎮 🎬 ✈️ 💊 🏋️ 📚 👪 👶 🐶 🎁 💼 📈 🏦 💰 💵 💳 🐷 🔧 ❤️ 📦'.split(' ');
const CURRENCY = '₫';
const APK_URL = 'https://github.com/williamdomm/personal-finance-pwa/releases/latest/download/personal-finance.apk';
const DATE_TXT = {
  en: {wd: ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'], wdLong: ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'],
    calWd: ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'], months: ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']},
  vi: {wd: ['CN', 'T2', 'T3', 'T4', 'T5', 'T6', 'T7'], wdLong: ['Chủ nhật', 'Thứ Hai', 'Thứ Ba', 'Thứ Tư', 'Thứ Năm', 'Thứ Sáu', 'Thứ Bảy'],
    calWd: ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'], months: ['Th1', 'Th2', 'Th3', 'Th4', 'Th5', 'Th6', 'Th7', 'Th8', 'Th9', 'Th10', 'Th11', 'Th12']}
};

/* Default data – fixed IDs so several devices seeding at once never create duplicates */
const SEED_CATS = [
  ['c_food', 'expense', '🍜', '#ef4444'], ['c_transport', 'expense', '🛵', '#f97316'], ['c_housing', 'expense', '🏠', '#a855f7'],
  ['c_bills', 'expense', '💡', '#eab308'], ['c_shopping', 'expense', '🛍️', '#ec4899'], ['c_entertainment', 'expense', '🎮', '#8b5cf6'],
  ['c_health', 'expense', '💊', '#14b8a6'], ['c_education', 'expense', '📚', '#3b82f6'], ['c_family', 'expense', '👪', '#f43f5e'],
  ['c_other_expense', 'expense', '📦', '#64748b'], ['c_salary', 'income', '💼', '#16a34a'], ['c_bonus', 'income', '🎁', '#22c55e'],
  ['c_business', 'income', '📈', '#0d9488'], ['c_interest', 'income', '🏦', '#0284c7'], ['c_other_income', 'income', '💰', '#65a30d']
];
const SEED_WALLETS = [['w_cash', '💵'], ['w_bank', '🏦']];

const DEFAULT_PREFS = {defaultWallet: 'w_bank', lang: '', theme: 'auto', ai: true, bubble: true, bubblePos: null, quickMode: 'quick'};
let S = {
  transactions: [], wallets: [], categories: [], budgets: [], seeded: false,
  sync: {url: '', key: '', serverTs: 0, lastSync: 0, lastError: ''},
  prefs: {...DEFAULT_PREFS},
  inbox: [],      // transactions detected from bank messages, waiting for confirmation (this device only)
  inboxSeen: []   // ids already handled, so the same message is never offered twice
};
let curMonth = today().slice(0, 7);
let tab = 'home';
let actView = 'list';      // Activity: list | calendar
let insView = 'reports';   // Insights: reports | budgets
let repType = 'expense';
let selDay = today();
let charts = {};
let syncing = false, syncTimer = null;
const filt = {wallet: '', type: '', q: ''};
const isNative = () => !!(window.Capacitor && window.Capacitor.isNativePlatform && window.Capacitor.isNativePlatform());

/* ================= Language ================= */
function lang() { return S.prefs.lang || (/^vi\b/i.test(navigator.language || '') ? 'vi' : 'en'); }
/** Translate a key, replacing {vars}. "(s)" becomes plural-aware in English. */
function L(key, vars) {
  const dict = window.I18N[lang()] || window.I18N.en;
  let s = dict[key] ?? window.I18N.en[key] ?? key;
  if (vars) s = s.replace(/\{(\w+)\}/g, (_, k) => vars[k] ?? '');
  if (vars && 'n' in vars) s = s.replace('(s)', +vars.n === 1 ? '' : 's');
  return s.replace('(s)', '');
}
const D = () => DATE_TXT[lang()] || DATE_TXT.en;
/** Seed categories / wallets keep their English name in the data; show it in the current language. */
function seedName(rec) {
  const en = window.SEED_NAMES.en[rec.id];
  return en && rec.name === en ? (window.SEED_NAMES[lang()][rec.id] || en) : rec.name;
}

/* ================= Theme ================= */
let themeTimer = null;
function effectiveTheme() {
  const t = S.prefs.theme || 'auto';
  if (t === 'light' || t === 'dark') return t;
  const h = new Date().getHours();                 // auto: by local time
  return h >= 18 || h < 6 ? 'dark' : 'light';
}
function applyTheme() {
  const th = effectiveTheme();
  if (document.documentElement.dataset.theme !== th) {
    document.documentElement.dataset.theme = th;
    document.querySelectorAll('meta[name=theme-color]').forEach(m => m.content = th === 'dark' ? '#0b0d14' : '#f4f5fa');
    if (Object.keys(charts).length) render();      // charts read the theme colors
  }
  try { localStorage.setItem('pf-theme', th); } catch (e) { /* storage unavailable */ }  // read by index.html before first paint
  clearInterval(themeTimer);
  if ((S.prefs.theme || 'auto') === 'auto') themeTimer = setInterval(applyTheme, 60 * 1000);
}

/* ================= On-device storage (IndexedDB) ================= */
const idb = {
  _db: null,
  open() {
    return this._db || (this._db = new Promise((res, rej) => {
      const r = indexedDB.open(window.PFDemo ? PFDemo.dbName : 'personal-finance', 1);
      r.onupgradeneeded = () => r.result.createObjectStore('kv');
      r.onsuccess = () => res(r.result);
      r.onerror = () => rej(r.error);
    }));
  },
  async get(k) {
    const db = await this.open();
    return new Promise((res, rej) => { const q = db.transaction('kv').objectStore('kv').get(k); q.onsuccess = () => res(q.result); q.onerror = () => rej(q.error); });
  },
  async set(k, v) {
    const db = await this.open();
    return new Promise((res, rej) => { const tx = db.transaction('kv', 'readwrite'); tx.objectStore('kv').put(v, k); tx.oncomplete = () => res(); tx.onerror = () => rej(tx.error); });
  }
};
let saveChain = Promise.resolve();
function persist() {
  const snap = JSON.parse(JSON.stringify(S));
  saveChain = saveChain.then(() => idb.set('state', snap)).catch(e => toast(e.message, 'err'));
  return saveChain;
}

/* ================= Helpers ================= */
const $ = id => document.getElementById(id);
function esc(s) { return String(s ?? '').replace(/[&<>"']/g, c => ({'&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'}[c])); }
const numLocale = () => lang() === 'vi' ? 'vi-VN' : 'en-US';
function fmt(n) { return new Intl.NumberFormat(numLocale()).format(Math.round(+n || 0)) + ' ' + CURRENCY; }
function fmtShort(n) {
  n = +n || 0; const a = Math.abs(n), s = n < 0 ? '−' : '', vi = lang() === 'vi';
  if (a >= 1e9) return s + (a / 1e9).toLocaleString(numLocale(), {maximumFractionDigits: 2}) + (vi ? ' tỷ' : 'B');
  if (a >= 1e6) return s + (a / 1e6).toLocaleString(numLocale(), {maximumFractionDigits: 1}) + (vi ? ' tr' : 'M');
  return s + fmt(a);
}
function fmtCompact(n) {
  const a = Math.abs(+n || 0), vi = lang() === 'vi';
  if (a >= 1e9) return (a / 1e9).toLocaleString(numLocale(), {maximumFractionDigits: 1}) + (vi ? 'tỷ' : 'B');
  if (a >= 1e6) return (a / 1e6).toLocaleString(numLocale(), {maximumFractionDigits: a >= 1e7 ? 0 : 1}) + (vi ? 'tr' : 'M');
  if (a >= 1e3) return Math.round(a / 1e3) + 'k';
  return String(Math.round(a));
}
function pad(n) { return String(n).padStart(2, '0'); }
function today() { const d = new Date(); return d.getFullYear() + '-' + pad(d.getMonth() + 1) + '-' + pad(d.getDate()); }
function stamp() { const d = new Date(); return today() + ' ' + pad(d.getHours()) + ':' + pad(d.getMinutes()) + ':' + pad(d.getSeconds()); }
function timeAgo(ms) {
  if (!ms) return L('time.never');
  const s = (Date.now() - ms) / 1000;
  if (s < 60) return L('time.now');
  if (s < 3600) return L('time.min', {n: Math.floor(s / 60)});
  if (s < 86400) return L('time.hour', {n: Math.floor(s / 3600)});
  const d = new Date(ms); return fmtDate(today().slice(0, 0) + d.getFullYear() + '-' + pad(d.getMonth() + 1) + '-' + pad(d.getDate())) + ' ' + pad(d.getHours()) + ':' + pad(d.getMinutes());
}
function newId(p) { return p + Date.now().toString(36) + Math.random().toString(36).slice(2, 7); }
function ym(d) { return String(d).slice(0, 7); }
function fmtDate(s) { return lang() === 'vi' ? Number(s.slice(8, 10)) + '/' + Number(s.slice(5, 7)) : D().months[Number(s.slice(5, 7)) - 1] + ' ' + Number(s.slice(8, 10)); }
function fmtDayLong(s) {
  if (s === today()) return L('today') + ', ' + fmtDate(s);
  return D().wdLong[new Date(s + 'T00:00:00').getDay()] + ', ' + fmtDate(s);
}
function monthName(m) { return lang() === 'vi' ? `Tháng ${Number(m.slice(5))}/${m.slice(0, 4)}` : D().months[Number(m.slice(5)) - 1] + ' ' + m.slice(0, 4); }
function shiftMonth(m, d) {
  let [y, mo] = m.split('-').map(Number); mo += d;
  while (mo < 1) { mo += 12; y--; } while (mo > 12) { mo -= 12; y++; }
  return y + '-' + pad(mo);
}
function safeColor(c) { return /^#[0-9a-fA-F]{6}$/.test(c) ? c : '#94a3b8'; }
function parseMoney(v) { v = String(v || ''); const neg = v.trim().startsWith('-'); const d = v.replace(/\D/g, ''); return (neg ? -1 : 1) * Number(d || 0); }
function moneyStr(n) { return n ? Number(n).toLocaleString(numLocale()) : ''; }
function bindMoney(el) {
  el.addEventListener('input', () => {
    const neg = el.dataset.neg && el.value.trim().startsWith('-');
    const d = el.value.replace(/\D/g, '');
    el.value = (neg ? '-' : '') + (d ? Number(d).toLocaleString(numLocale()) : '');
  });
}
let toastTimer;
/** toast(message, 'err'?, {label, fn}?) – an optional action button, e.g. Undo */
function toast(msg, type, action) {
  const t = $('toast');
  t.innerHTML = esc(msg) + (action ? ` <button id="toastAct">${esc(action.label)}</button>` : '');
  t.className = 'show' + (type === 'err' ? ' err' : '') + (action ? ' act' : '');
  if (action) $('toastAct').onclick = () => { t.className = ''; action.fn(); };
  clearTimeout(toastTimer); toastTimer = setTimeout(() => t.className = '', action ? 5000 : 2600);
}

/* ================= Data access ================= */
const live = t => S[t].filter(r => !r.deleted);
const byId = (t, id) => S[t].find(r => r.id === id);
function catOf(id) { const c = byId('categories', id); return c ? {...c, name: seedName(c)} : {name: L('unknown'), icon: '❔', color: '#94a3b8'}; }
function catColor(id) { return safeColor(catOf(id).color); }
function walletName(id) { const w = byId('wallets', id); return w ? seedName(w) : L('unknown'); }
function defaultWalletId() {
  const ws = live('wallets');
  return (ws.find(w => w.id === S.prefs.defaultWallet) || ws.find(w => w.id === 'w_bank') || ws[0] || {}).id;
}
function monthTx(m = curMonth) { return live('transactions').filter(t => ym(t.date) === m); }
function sortTx(list) { return [...list].sort((a, b) => (b.date + b.createdAt).localeCompare(a.date + a.createdAt)); }
function sums(list) {
  let inc = 0, exp = 0;
  list.forEach(t => { if (t.type === 'income') inc += +t.amount; else if (t.type === 'expense') exp += +t.amount; });
  return {inc, exp};
}
function spent(catId, m) { return monthTx(m).filter(t => t.type === 'expense' && t.categoryId === catId).reduce((s, t) => s + +t.amount, 0); }
function walletBalance(id) {
  const w = byId('wallets', id);
  let b = +(w ? w.initial : 0);
  live('transactions').forEach(t => {
    const a = +t.amount;
    if (t.type === 'income' && t.walletId === id) b += a;
    else if (t.type === 'expense' && t.walletId === id) b -= a;
    else if (t.type === 'transfer') { if (t.walletId === id) b -= a; if (t.toWalletId === id) b += a; }
  });
  return b;
}

/** Create/update a local record and flag it for sync. */
function upsert(t, rec, prefix) {
  const list = S[t];
  const i = rec.id ? list.findIndex(r => r.id === rec.id) : -1;
  const old = i >= 0 ? list[i] : null;
  const r = Object.assign({}, old, rec);
  if (!r.id) r.id = newId(prefix);
  r.updatedAt = Math.max(Date.now(), (old ? +old.updatedAt : 0) + 1);
  r.deleted = rec.deleted ? 1 : 0;
  r._dirty = 1;
  if (i >= 0) list[i] = r; else list.push(r);
  return r;
}
function softDelete(t, id) { const r = byId(t, id); if (r) upsert(t, Object.assign({}, r, {deleted: 1})); }

/** After every change: save locally → re-render → schedule a sync. */
function commit(msg, action) {
  closeModal();
  if (msg) toast(msg, '', action);
  persist(); render(); setSyncUI(); scheduleSync();
}

function ensureSeed() {
  if (S.seeded) return;
  const base = {updatedAt: 1, deleted: 0, _dirty: 1};
  SEED_CATS.forEach(([id, type, icon, color]) => { if (!byId('categories', id)) S.categories.push({id, name: window.SEED_NAMES.en[id], type, icon, color, ...base}); });
  SEED_WALLETS.forEach(([id, icon]) => { if (!byId('wallets', id)) S.wallets.push({id, name: window.SEED_NAMES.en[id], initial: 0, icon, ...base}); });
  S.seeded = true;
}

/* ================= Sync with Google Sheets ================= */
function pendingCount() { return TABLES.reduce((n, t) => n + S[t].filter(r => r._dirty).length, 0); }
function syncReady() { return !!(S.sync.url && S.sync.key); }

function setSyncUI() {
  const b = $('syncBtn'); const n = pendingCount(); let txt, cls = '';
  if (!syncReady()) txt = L('sync.local');
  else if (syncing) { txt = L('sync.busy'); cls = 'busy'; }
  else if (!navigator.onLine) { txt = n ? L('sync.offlineN', {n}) : L('sync.offline'); cls = n ? 'warn' : ''; }
  else if (S.sync.lastError) { txt = L('sync.error'); cls = 'err'; }
  else if (n) { txt = L('sync.pending', {n}); cls = 'warn'; }
  else { txt = L('sync.ok'); cls = 'ok'; }
  b.innerHTML = `<i class="dot"></i>${esc(txt)}`; b.className = 'sync ' + cls;
  const info = $('syncInfo'); if (info) info.innerHTML = syncInfoHtml();
}
function syncInfoHtml() {
  if (!syncReady()) return L('sync.notConnected');
  return L('sync.info', {when: timeAgo(S.sync.lastSync), n: pendingCount()}) + (S.sync.lastError ? `<div class="alert">${esc(S.sync.lastError)}</div>` : '');
}
function scheduleSync(delay = 3000) {
  clearTimeout(syncTimer);
  if (syncReady() && navigator.onLine) syncTimer = setTimeout(() => sync(false), delay);
}

async function api(body, url = S.sync.url) {
  const ctrl = new AbortController(); const to = setTimeout(() => ctrl.abort(), 45000);
  try {
    const res = await fetch(url, {
      method: 'POST', redirect: 'follow', signal: ctrl.signal,
      headers: {'Content-Type': 'text/plain;charset=utf-8'}, // avoids a CORS preflight
      body: JSON.stringify(body)
    });
    const text = await res.text();
    let data;
    try { data = JSON.parse(text); } catch (e) { throw new Error(L('sync.badData')); }
    if (!data.ok) throw new Error(data.error || L('sync.unknown'));
    return data;
  } catch (e) {
    if (e.name === 'AbortError') throw new Error(L('sync.timeout'));
    if (e instanceof TypeError) throw new Error(L('sync.unreachable'));
    throw e;
  } finally { clearTimeout(to); }
}

async function sync(manual) {
  if (!syncReady()) { if (manual) toast(L('sync.notSetUp'), 'err'); return; }
  if (!navigator.onLine) { if (manual) toast(L('sync.offlineLater'), 'err'); setSyncUI(); return; }
  if (syncing) return;
  syncing = true; setSyncUI();
  try {
    const changes = {}, sent = {};
    TABLES.forEach(t => {
      changes[t] = S[t].filter(r => r._dirty).map(r => { const o = {...r}; delete o._dirty; return o; });
      sent[t] = new Map(changes[t].map(r => [r.id, r.updatedAt]));
    });
    const data = await api({key: S.sync.key, action: 'sync', since: S.sync.serverTs, changes});
    TABLES.forEach(t => S[t].forEach(r => { if (r._dirty && sent[t].get(r.id) === r.updatedAt) delete r._dirty; }));
    let received = 0;
    TABLES.forEach(t => {
      const idx = new Map(S[t].map((r, i) => [r.id, i]));
      (data.changes[t] || []).forEach(inc => {
        delete inc.syncedAt;
        const i = idx.get(inc.id);
        if (i === undefined) { idx.set(inc.id, S[t].length); S[t].push(inc); received++; return; }
        const loc = S[t][i];
        if (loc._dirty && +loc.updatedAt > +inc.updatedAt) return; // local copy is newer → keep it, push next time
        if (+loc.updatedAt !== +inc.updatedAt) received++;
        S[t][i] = inc;
      });
    });
    S.sync.serverTs = data.serverTs;
    S.sync.lastSync = Date.now();
    S.sync.lastError = '';
    await persist();
    if (received && $('modal').classList.contains('hidden') && !(document.activeElement && document.activeElement.tagName === 'INPUT')) render();
    if (manual) toast(received ? L('sync.doneN', {n: received}) : L('sync.done'));
  } catch (e) {
    S.sync.lastError = e.message;
    persist();
    if (manual) toast(L('sync.errorX', {e: e.message}), 'err');
  } finally {
    syncing = false; setSyncUI();
    if (pendingCount() && !S.sync.lastError) scheduleSync(1500);
  }
}

/* ================= Icons ================= */
const ICON = {
  home: '<path d="M3 10.5 12 3l9 7.5V20a1 1 0 0 1-1 1h-5v-6h-6v6H4a1 1 0 0 1-1-1z"/>',
  activity: '<path d="M8 6h13M8 12h13M8 18h13"/><circle cx="3.5" cy="6" r="1"/><circle cx="3.5" cy="12" r="1"/><circle cx="3.5" cy="18" r="1"/>',
  insights: '<path d="M21 12a9 9 0 1 1-9-9v9z"/><path d="M15 3.4A9 9 0 0 1 20.6 9H15z"/>',
  settings: '<path d="M4 7h9M17 7h3M4 17h3M11 17h9"/><circle cx="15" cy="7" r="2"/><circle cx="9" cy="17" r="2"/>',
  plus: '<path d="M12 5v14M5 12h14"/>',
  sun: '<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M2 12h2M20 12h2M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4"/>',
  moon: '<path d="M21 12.8A9 9 0 1 1 11.2 3a7 7 0 0 0 9.8 9.8z"/>',
  arrowIn: '<path d="M17 7 7 17M7 9v8h8"/>',
  arrowOut: '<path d="M7 17 17 7M9 7h8v8"/>',
  mic: '<rect x="9" y="3" width="6" height="11" rx="3"/><path d="M5 11a7 7 0 0 0 14 0M12 18v3"/>',
  send: '<path d="M12 19V5M5 12l7-7 7 7"/>',
  spark: '<path d="M12 3l1.8 4.9L19 9.7l-5.2 1.8L12 16.4l-1.8-4.9L5 9.7l5.2-1.8zM19 15l.8 2.2L22 18l-2.2.8L19 21l-.8-2.2L16 18l2.2-.8z"/>',
  repeat: '<path d="M17 2l4 4-4 4"/><path d="M3 11V9a3 3 0 0 1 3-3h15M7 22l-4-4 4-4"/><path d="M21 13v2a3 3 0 0 1-3 3H3"/>'
};
const svg = (n, cls = 'i') => `<svg class="${cls}" viewBox="0 0 24 24" aria-hidden="true">${ICON[n]}</svg>`;

/* ================= Rendering ================= */
function go(t) { tab = t; render(); window.scrollTo(0, 0); }
function render() {
  document.documentElement.lang = lang();
  document.querySelectorAll('nav.tabs button[data-tab]').forEach(b => {
    b.classList.toggle('on', b.dataset.tab === tab);
    b.innerHTML = svg(b.dataset.tab) + L('nav.' + b.dataset.tab);
  });
  const h = new Date().getHours();
  $('hdTitle').textContent = tab === 'home' ? L(h < 12 ? 'greet.morning' : h < 18 ? 'greet.afternoon' : 'greet.evening') : L('title.' + tab);
  $('hdSub').textContent = tab === 'home' ? D().wdLong[new Date().getDay()] + ', ' + fmtDate(today()) : '';
  $('monthBar').classList.toggle('hidden', tab === 'settings');
  $('monthLabel').textContent = monthName(curMonth);
  $('prevM').setAttribute('aria-label', L('month.prev')); $('nextM').setAttribute('aria-label', L('month.next'));
  Object.values(charts).forEach(c => c.destroy()); charts = {};
  ({home: renderHome, activity: renderActivity, insights: renderInsights, settings: renderSettings})[tab]($('view'));
  setSyncUI();
}

function txItem(t, showDate = true) {
  let icon, color, name, sign, cls, where;
  if (t.type === 'transfer') {
    icon = '🔁'; color = '#3b82f6'; name = L('transfer'); cls = 'tr'; sign = '';
    where = walletName(t.walletId) + ' → ' + walletName(t.toWalletId);
  } else {
    const c = catOf(t.categoryId); icon = c.icon; color = safeColor(c.color); name = c.name;
    cls = t.type === 'income' ? 'inc' : ''; sign = t.type === 'income' ? '+' : '−'; where = walletName(t.walletId);
  }
  const sub = [showDate ? fmtDate(t.date) : '', where, t.note].filter(Boolean).join(' · ');
  return `<div class="tx" data-tx="${esc(t.id)}">
    <div class="ico" style="background:${color}1f">${esc(icon)}</div>
    <div class="mid"><div class="name">${esc(name)}</div><div class="sub">${esc(sub)}</div></div>
    <div class="amt ${cls}">${sign}${fmt(t.amount)}</div></div>`;
}

function progress(a, l, color) {
  const p = l > 0 ? Math.min(100, a / l * 100) : 0;
  const col = color || (a > l ? 'var(--exp)' : p >= 80 ? 'var(--warn)' : 'var(--inc)');
  return `<div class="bar"><i style="width:${p}%;background:${col}"></i></div>`;
}

function budgetAlerts() {
  return live('budgets').map(b => {
    const sp = spent(b.categoryId, curMonth), pct = b.limit > 0 ? sp / b.limit * 100 : 0, c = esc(catOf(b.categoryId).name);
    if (pct >= 100) return `<div class="alert">⚠️ <span>${L('alert.over', {c, x: fmtShort(sp - b.limit), p: pct.toFixed(0)})}</span></div>`;
    if (pct >= 80) return `<div class="alert warn">🔔 <span>${L('alert.near', {c, p: pct.toFixed(0)})}</span></div>`;
    return '';
  }).join('');
}
const emptyState = (ill, text) => `<div class="empty"><span class="ill">${ill}</span>${text}</div>`;
function segHtml(id, items, cur, attr) {
  return `<div class="seg top" id="${id}">${items.map(([k, l]) => `<button data-${attr}="${k}" class="${cur === k ? 'on' : ''}">${l}</button>`).join('')}</div>`;
}

/* ================= Tab: Home ================= */
function renderHome(v) {
  const wallets = live('wallets');
  const total = wallets.reduce((s, w) => s + walletBalance(w.id), 0);
  const {inc, exp} = sums(monthTx());
  const prev = sums(monthTx(shiftMonth(curMonth, -1)));
  const pctChange = (a, b) => b ? Math.round((a - b) / b * 100) : null;
  const delta = d => d === null ? `<div class="delta">${L('home.noLast')}</div>`
    : `<div class="delta ${d > 0 ? 'up' : d < 0 ? 'down' : ''}">${d > 0 ? '▲' : d < 0 ? '▼' : '='} ${L('home.vsLast', {d: Math.abs(d)})}</div>`;
  const by = {};
  monthTx().filter(t => t.type === 'expense').forEach(t => by[t.categoryId] = (by[t.categoryId] || 0) + +t.amount);
  const top = Object.entries(by).sort((a, b) => b[1] - a[1]).slice(0, 4);
  const max = top.length ? top[0][1] : 1;
  const recent = sortTx(live('transactions')).slice(0, 5);
  const alerts = budgetAlerts();
  const nIn = S.inbox.length;

  v.innerHTML = `
  ${nIn ? `<button class="inbox-banner" data-inbox="1"><span class="ib-ico">📥</span><span><b>${L('home.inboxN', {n: nIn})}</b><br><small>${L('home.inboxFrom')}</small></span><span class="go">${L('home.review')}</span></button>` : ''}
  <div class="hero">
    <div class="lbl">${L('home.balance')}</div>
    <div class="amt-xl">${fmt(total)}</div>
    <div class="chips">${wallets.map(w => { const b = walletBalance(w.id);
      return `<div class="chip" data-wallet="${esc(w.id)}"><div>${esc(w.icon)} ${esc(seedName(w))}</div><b class="${b < 0 ? 'exp' : ''}">${fmt(b)}</b></div>`; }).join('')}</div>
  </div>
  <div class="tiles">
    <div class="tile in"><div class="tico">${svg('arrowIn')}</div><div class="muted">${L('income')}</div><div class="v">${fmtShort(inc)}</div>${delta(pctChange(inc, prev.inc))}</div>
    <div class="tile out"><div class="tico">${svg('arrowOut')}</div><div class="muted">${L('expenses')}</div><div class="v">${fmtShort(exp)}</div>${delta(pctChange(exp, prev.exp))}</div>
  </div>
  ${alerts ? `<div class="card" style="padding:4px 12px 12px">${alerts}</div>` : ''}
  ${top.length ? `<div class="sec"><h3>${L('home.top')}</h3><button class="link" data-goto="insights:reports">${L('home.seeReport')}</button></div>
  <div class="card spend">${top.map(([id, a]) => { const c = catOf(id);
    return `<div><div class="row"><span>${esc(c.icon)} ${esc(c.name)}</span><b>${fmt(a)}</b></div>${progress(a, max, catColor(id))}</div>`; }).join('<div style="height:8px"></div>')}</div>` : ''}
  <div class="sec"><h3>${L('home.recent')}</h3><button class="link" data-goto="activity:list">${L('seeAll')}</button></div>
  <div class="card" style="padding:4px 16px">${recent.length ? recent.map(t => txItem(t)).join('') : emptyState('🧾', L('home.empty'))}</div>`;
}

/* ================= Tab: Activity (list + calendar) ================= */
function renderActivity(v) {
  v.innerHTML = segHtml('actSeg', [['list', L('act.list')], ['calendar', L('act.calendar')]], actView, 'act') + '<div id="actBody"></div>';
  $('actSeg').onclick = e => { const b = e.target.closest('[data-act]'); if (b) { actView = b.dataset.act; renderActivity(v); } };
  if (actView === 'list') renderTx($('actBody')); else renderCal($('actBody'));
}

function renderTx(v) {
  v.innerHTML = `
  <div class="card">
    <div class="filters">
      <select id="fw"><option value="">${L('act.allWallets')}</option>${live('wallets').map(w => `<option value="${esc(w.id)}" ${filt.wallet === w.id ? 'selected' : ''}>${esc(seedName(w))}</option>`).join('')}</select>
      <select id="ft">${[['', L('act.allTypes')], ['expense', L('expenses')], ['income', L('income')], ['transfer', L('transfer')]].map(([k, l]) => `<option value="${k}" ${filt.type === k ? 'selected' : ''}>${l}</option>`).join('')}</select>
      <input id="fq" type="search" placeholder="${L('act.search')}" value="${esc(filt.q)}">
    </div>
    <div id="txSum" class="muted"></div>
  </div>
  <div id="txList"></div>`;
  $('fw').onchange = e => { filt.wallet = e.target.value; renderTxList(); };
  $('ft').onchange = e => { filt.type = e.target.value; renderTxList(); };
  $('fq').oninput = e => { filt.q = e.target.value; renderTxList(); };
  renderTxList();
}
function renderTxList() {
  const q = BankParser.fold(filt.q.trim()).toLowerCase();
  const list = sortTx(monthTx().filter(t =>
    (!filt.wallet || t.walletId === filt.wallet || t.toWalletId === filt.wallet) &&
    (!filt.type || t.type === filt.type) &&
    (!q || BankParser.fold([t.note, catOf(t.categoryId).name, walletName(t.walletId), t.toWalletId ? walletName(t.toWalletId) : ''].join(' ')).toLowerCase().includes(q))));
  const {inc, exp} = sums(list);
  $('txSum').innerHTML = `${L('act.count', {n: list.length})} · <span class="inc">+${fmt(inc)}</span> · <span class="exp">−${fmt(exp)}</span>`;
  if (!list.length) { $('txList').innerHTML = `<div class="card empty">${L('act.emptyMonth')}</div>`; return; }
  const groups = {};
  list.forEach(t => (groups[t.date] = groups[t.date] || []).push(t));
  $('txList').innerHTML = Object.keys(groups).map(d => {
    const g = groups[d], s = sums(g);
    return `<div class="day"><span>${fmtDayLong(d)}</span><span>${s.inc ? '<span class="inc">+' + fmt(s.inc) + '</span> ' : ''}${s.exp ? '<span class="exp">−' + fmt(s.exp) + '</span>' : ''}</span></div>
      <div class="card" style="padding:2px 14px">${g.map(t => txItem(t, false)).join('')}</div>`;
  }).join('');
}

function renderCal(v, keepScroll) {
  const [y, m] = curMonth.split('-').map(Number);
  if (ym(selDay) !== curMonth) selDay = ym(today()) === curMonth ? today() : curMonth + '-01';
  const list = monthTx();
  const byDay = {};
  list.forEach(t => {
    const o = byDay[t.date] = byDay[t.date] || {inc: 0, exp: 0, tr: 0};
    if (t.type === 'income') o.inc += +t.amount; else if (t.type === 'expense') o.exp += +t.amount; else o.tr++;
  });
  const {inc, exp} = sums(list);
  const daysIn = new Date(y, m, 0).getDate();
  const lead = (new Date(y, m - 1, 1).getDay() + 6) % 7; // weeks start on Monday
  const daysPassed = ym(today()) === curMonth ? Number(today().slice(8)) : daysIn;
  const spendDays = Object.values(byDay).filter(o => o.exp > 0).length;

  let cells = '';
  for (let i = 0; i < lead; i++) cells += '<div class="d blank"></div>';
  for (let dd = 1; dd <= daysIn; dd++) {
    const ds = curMonth + '-' + pad(dd), o = byDay[ds];
    const cls = ['d', (lead + dd - 1) % 7 === 6 ? 'sun' : '', ds === today() ? 'today' : '', ds === selDay ? 'sel' : ''].join(' ');
    cells += `<div class="${cls}" data-day="${ds}"><span class="n">${dd}</span>` +
      (o && o.inc ? `<span class="i">+${fmtCompact(o.inc)}</span>` : '') +
      (o && o.exp ? `<span class="e">−${fmtCompact(o.exp)}</span>` : '') +
      (o && o.tr && !o.inc && !o.exp ? '<span class="t">🔁</span>' : '') + '</div>';
  }
  const dayList = sortTx(list.filter(t => t.date === selDay));
  const ds = sums(dayList);
  const avg = daysPassed ? Math.round(exp / daysPassed / 1000) * 1000 : 0;
  v.innerHTML = `
  <div class="card">
    <div class="grid3">
      <div><div class="muted">${L('income')}</div><b class="inc">${fmtShort(inc)}</b></div>
      <div><div class="muted">${L('expenses')}</div><b class="exp">${fmtShort(exp)}</b></div>
      <div><div class="muted">${L('net')}</div><b class="${inc - exp < 0 ? 'exp' : 'inc'}">${fmtShort(inc - exp)}</b></div>
    </div>
    <div class="muted" style="text-align:center;margin-top:8px">${L('cal.avg', {x: fmtShort(avg), n: spendDays})}</div>
  </div>
  <div class="card" style="padding:10px 8px">
    <div class="cal">${D().calWd.map((w, i) => `<div class="wd ${i === 6 ? 'sun' : ''}">${w}</div>`).join('')}${cells}</div>
  </div>
  <div class="card" id="dayDetail">
    <div class="row" style="margin-bottom:4px">
      <h3 style="margin:0">${fmtDayLong(selDay)}/${selDay.slice(0, 4)}</h3>
      <button class="btn sm" id="addOnDay">+ ${L('add')}</button>
    </div>
    ${dayList.length ? `<div class="muted">${L('act.count', {n: dayList.length})} · <span class="inc">${L('cal.in')} ${fmt(ds.inc)}</span> · <span class="exp">${L('cal.out')} ${fmt(ds.exp)}</span></div>
      ${dayList.map(t => txItem(t, false)).join('')}`
      : `<div class="empty" style="padding:16px 0">${L('cal.emptyDay')}</div>`}
  </div>`;
  $('addOnDay').onclick = () => openTxForm(null, selDay);
  if (keepScroll) {
    const r = $('dayDetail').getBoundingClientRect();
    if (r.top > window.innerHeight - 160) $('dayDetail').scrollIntoView({behavior: 'smooth', block: 'start'});
  }
}

function openMonthPicker() {
  let year = Number(curMonth.slice(0, 4));
  const draw = () => {
    const expBy = {};
    live('transactions').forEach(t => { if (t.type === 'expense' && t.date.startsWith(year + '-')) expBy[ym(t.date)] = (expBy[ym(t.date)] || 0) + +t.amount; });
    $('mgrid').innerHTML = D().months.map((name, i) => {
      const key = year + '-' + pad(i + 1);
      return `<button type="button" data-m="${key}" class="${key === curMonth ? 'on' : ''} ${key === ym(today()) ? 'now' : ''}">${lang() === 'vi' ? 'Tháng ' + (i + 1) : name}<small>${expBy[key] ? '−' + fmtCompact(expBy[key]) : ''}</small></button>`;
    }).join('');
    $('pyear').textContent = year;
  };
  openModal(`<h3>${L('mp.title')}</h3>
    <div class="yearbar"><button type="button" id="py-">‹</button><b id="pyear"></b><button type="button" id="py+">›</button></div>
    <div class="mgrid" id="mgrid"></div>
    <div class="hint" style="text-align:center">${L('mp.hint')}</div>
    <div class="actions"><button class="btn" id="mCancel">${L('close')}</button><button class="btn pri" id="pNow">${L('mp.now')}</button></div>`);
  draw();
  $('py-').onclick = () => { year--; draw(); };
  $('py+').onclick = () => { year++; draw(); };
  $('mgrid').onclick = e => { const b = e.target.closest('[data-m]'); if (b) { curMonth = b.dataset.m; closeModal(); render(); } };
  $('pNow').onclick = () => { curMonth = ym(today()); selDay = today(); closeModal(); render(); };
  $('mCancel').onclick = closeModal;
}

/* ================= Tab: Insights (reports + budgets) ================= */
function renderInsights(v) {
  v.innerHTML = segHtml('insSeg', [['reports', L('ins.reports')], ['budgets', L('ins.budgets')]], insView, 'ins') + '<div id="insBody"></div>';
  $('insSeg').onclick = e => { const b = e.target.closest('[data-ins]'); if (b) { insView = b.dataset.ins; render(); } };
  if (insView === 'reports') renderReport($('insBody')); else renderBudget($('insBody'));
}

function renderReport(v) {
  const by = {};
  monthTx().filter(t => t.type === repType).forEach(t => by[t.categoryId] = (by[t.categoryId] || 0) + +t.amount);
  const rows = Object.entries(by).sort((a, b) => b[1] - a[1]);
  const total = rows.reduce((s, r) => s + r[1], 0);
  const months = [...Array(6)].map((_, i) => shiftMonth(curMonth, i - 5));
  const ms = months.map(m => sums(monthTx(m)));
  const isExp = repType === 'expense';
  const sgn = (n, c) => (n ? c : '') + fmtShort(n);
  v.innerHTML = `
  <div class="card">
    <div class="seg">${['expense', 'income'].map(k => `<button class="${repType === k ? 'on' : ''}" data-rep="${k}">${k === 'expense' ? L('expenses') : L('income')}</button>`).join('')}</div>
    <div style="text-align:center;margin:14px 0 6px"><div class="muted">${L(isExp ? 'rep.totalExp' : 'rep.totalInc')}</div><div class="big ${isExp ? 'exp' : 'inc'}">${fmt(total)}</div></div>
    ${rows.length ? `<div style="position:relative;height:220px"><canvas id="pie"></canvas></div>
      <div class="legend" style="margin-top:10px">${rows.map(([id, a]) => `<div class="row">
        <span><span class="dot" style="background:${catColor(id)}"></span>${esc(catOf(id).icon)} ${esc(catOf(id).name)}</span>
        <span>${fmt(a)} <span class="muted">${(a / total * 100).toFixed(1)}%</span></span></div>`).join('')}</div>`
      : `<div class="empty">${L('rep.noData')}</div>`}
  </div>
  <div class="card">
    <h3>${L('rep.sixMonths')}</h3>
    <div style="position:relative;height:230px"><canvas id="barc"></canvas></div>
    <div class="legend" style="margin-top:10px">${months.map((m, i) => `<div class="row"><span>${monthName(m)}</span>
      <span><span class="inc">${sgn(ms[i].inc, '+')}</span> · <span class="exp">${sgn(ms[i].exp, '−')}</span> · <b class="${ms[i].inc - ms[i].exp < 0 ? 'exp' : 'inc'}">${fmtShort(ms[i].inc - ms[i].exp)}</b></span></div>`).reverse().join('')}</div>
  </div>`;
  if (!window.Chart) return;
  const css = getComputedStyle(document.documentElement), cv = n => css.getPropertyValue(n).trim();
  Chart.defaults.font.family = "'Jakarta', system-ui, sans-serif";
  Chart.defaults.color = cv('--muted');
  if (rows.length) {
    charts.pie = new Chart($('pie'), {
      type: 'doughnut',
      data: {labels: rows.map(r => catOf(r[0]).name), datasets: [{data: rows.map(r => r[1]), backgroundColor: rows.map(r => catColor(r[0])), borderWidth: 3, borderColor: cv('--card'), borderRadius: 6}]},
      options: {maintainAspectRatio: false, cutout: '62%', plugins: {legend: {display: false}, tooltip: {callbacks: {label: c => ' ' + c.label + ': ' + fmt(c.raw)}}}}
    });
  }
  charts.bar = new Chart($('barc'), {
    type: 'bar',
    data: {labels: months.map(m => D().months[Number(m.slice(5)) - 1]),
      datasets: [{label: L('income'), data: ms.map(s => s.inc), backgroundColor: cv('--inc'), borderRadius: 8, borderSkipped: false, maxBarThickness: 18},
                 {label: L('expenses'), data: ms.map(s => s.exp), backgroundColor: cv('--exp'), borderRadius: 8, borderSkipped: false, maxBarThickness: 18}]},
    options: {maintainAspectRatio: false, scales: {x: {grid: {display: false}, border: {display: false}}, y: {grid: {color: cv('--line')}, border: {display: false}, ticks: {callback: x => fmtShort(x)}}},
      plugins: {legend: {labels: {usePointStyle: true, pointStyle: 'rectRounded'}}, tooltip: {callbacks: {label: c => ' ' + c.dataset.label + ': ' + fmt(c.raw)}}}}
  });
}

function renderBudget(v) {
  const items = live('budgets').map(b => { const sp = spent(b.categoryId, curMonth); return {b, sp, pct: b.limit > 0 ? sp / b.limit * 100 : 0}; })
    .sort((a, b) => b.pct - a.pct);
  const tl = items.reduce((s, i) => s + +i.b.limit, 0), ts = items.reduce((s, i) => s + i.sp, 0);
  v.innerHTML = `
  ${items.length ? `<div class="card">
    <div class="muted">${L('bud.spentOf')}</div>
    <div class="big">${fmtShort(ts)} <span class="muted" style="font-size:16px">/ ${fmtShort(tl)}</span></div>
    ${progress(ts, tl)}
    <div class="muted" style="margin-top:6px">${tl - ts >= 0 ? L('bud.left', {x: fmt(tl - ts)}) : '<span class="exp">' + L('bud.over', {x: fmt(ts - tl)}) + '</span>'}</div>
  </div>` : ''}
  <div class="card">
    ${items.length ? items.map(({b, sp, pct}) => { const c = catOf(b.categoryId);
      return `<div class="tx" data-budget="${esc(b.id)}">
        <div class="ico" style="background:${safeColor(c.color)}22">${esc(c.icon)}</div>
        <div class="mid">
          <div class="row"><span class="name">${esc(c.name)}</span><span class="muted">${pct.toFixed(0)}%</span></div>
          ${progress(sp, b.limit)}
          <div class="row muted" style="margin-top:4px"><span>${fmtShort(sp)} / ${fmtShort(b.limit)}</span>
            <span class="${sp > b.limit ? 'exp' : ''}">${sp <= b.limit ? L('bud.left', {x: fmtShort(b.limit - sp)}) : L('bud.overShort', {x: fmtShort(sp - b.limit)})}</span></div>
        </div></div>`; }).join('')
      : emptyState('🎯', L('bud.empty'))}
    <button class="btn pri block" style="margin-top:10px" id="addBudget">${L('bud.add')}</button>
  </div>`;
  $('addBudget').onclick = () => openBudgetForm(null);
}

/* ================= Tab: Settings ================= */
function renderSettings(v) {
  const opt = (val, cur, label) => `<option value="${val}" ${val === cur ? 'selected' : ''}>${label}</option>`;
  v.innerHTML = `
  <div class="card">
    <h3>${L('set.appearance')}</h3>
    <label class="f" style="margin-top:0">${L('set.language')}</label>
    <div class="seg" id="langSeg">${[['vi', '🇻🇳 Tiếng Việt'], ['en', '🇬🇧 English']].map(([k, l]) => `<button type="button" data-lang="${k}" class="${lang() === k ? 'on' : ''}">${l}</button>`).join('')}</div>
    <div class="theme-row" style="margin-top:16px">
      <div><b>${L('set.theme')}</b><span>${L(effectiveTheme() === 'dark' ? 'theme.dark' : 'theme.light')}${S.prefs.theme === 'auto' ? ' · ' + L('theme.autoShort') : ''}</span></div>
      <button type="button" class="tt ${effectiveTheme() === 'dark' ? 'dark' : ''}" id="themeTgl" role="switch" aria-checked="${effectiveTheme() === 'dark'}" aria-label="${L('theme.dark')}">
        ${svg('sun', 'side l')}${svg('moon', 'side r')}<span class="knob">${svg(effectiveTheme() === 'dark' ? 'moon' : 'sun')}</span></button>
    </div>
    <label class="switch-row"><span>${L('theme.auto')}<small>${L('theme.autoHint')}</small></span><input type="checkbox" id="themeAuto" ${S.prefs.theme === 'auto' ? 'checked' : ''}></label>
  </div>
  <div class="card">
    <h3>${L('set.prefs')}</h3>
    <label class="f" style="margin-top:0">${L('set.defWallet')}</label>
    <select id="defWallet">${live('wallets').map(w => opt(w.id, defaultWalletId(), esc(w.icon) + ' ' + esc(seedName(w)))).join('')}</select>
    <div class="hint">${L('set.defWalletHint')}</div>
    <label class="switch-row" style="margin-top:14px"><span>${L('set.bubble')}</span><input type="checkbox" id="bubbleOn" ${S.prefs.bubble !== false ? 'checked' : ''}></label>
    <div class="hint" style="margin-top:0">${L('set.bubbleHint')}</div>
    <button class="btn sm" id="bubbleReset" style="margin-top:8px">${L('set.bubbleReset')}</button>
  </div>
  <div class="card">
    <h3>${L('set.sync')}</h3>
    <div class="muted" id="syncInfo">${syncInfoHtml()}</div>
    <label class="f">${L('set.url')}</label>
    <input id="sUrl" placeholder="https://script.google.com/macros/s/…/exec" value="${esc(S.sync.url)}" autocomplete="off">
    <label class="f">${L('set.key')}</label>
    <input id="sKey" placeholder="${L('set.keyPh')}" value="${esc(S.sync.key)}" autocomplete="off">
    <div class="hint">${L('set.syncHint')}</div>
    <div class="actions"><button class="btn" id="sSave">${L('set.connect')}</button><button class="btn pri" id="sNow">${L('set.syncNow')}</button></div>
  </div>
  <div class="card">
    <h3>${L('set.ai')}</h3>
    <label class="switch-row"><span>${L('set.aiOn')}</span><input type="checkbox" id="aiOn" ${S.prefs.ai !== false ? 'checked' : ''}></label>
    <div class="ai-row"><span>${L('set.aiNano')}</span><span id="aiNano" class="muted">…</span></div>
    <div class="ai-row"><span>${L('set.aiCloud')}</span><span id="aiCloud" class="muted">…</span></div>
    <button class="btn block hidden" id="nanoDl" style="margin-top:8px">${L('set.aiDl')}</button>
    <div class="hint">${L('set.aiHint')}</div>
  </div>
  <div class="card">
    <h3>${L('set.bank')}</h3>
    ${isNative() ? `<div class="muted" id="notifState">${L('set.checking')}</div>
      <div class="hint">${L('set.bankHintNative')}</div>
      <div class="actions"><button class="btn" id="openInbox">${L('set.inbox', {n: S.inbox.length})}</button><button class="btn pri" id="notifBtn">${L('set.enable')}</button></div>`
    : `<div class="hint" style="margin-top:0">${L('set.bankHintWeb')}</div>
      <div class="actions"><a class="btn" href="${APK_URL}" target="_blank" rel="noopener" style="text-decoration:none;text-align:center">${L('set.androidApp')}</a><button class="btn pri" id="openInbox">${L('set.inbox', {n: S.inbox.length})}</button></div>`}
  </div>
  <div class="card">
    <div class="row" style="margin-bottom:4px"><h3 style="margin:0">${L('set.wallets')}</h3><button class="btn sm" id="addWallet">${L('set.addWallet')}</button></div>
    ${live('wallets').map(w => { const b = walletBalance(w.id);
      return `<div class="tx" data-wallet="${esc(w.id)}"><div class="ico" style="background:var(--card-2)">${esc(w.icon)}</div>
        <div class="mid"><div class="name">${esc(seedName(w))}</div><div class="sub">${L('set.opening', {x: fmt(w.initial)})}</div></div>
        <div class="amt ${b < 0 ? 'exp' : ''}">${fmt(b)}</div></div>`; }).join('') || `<div class="empty">${L('set.noWallets')}</div>`}
  </div>
  ${['expense', 'income'].map(tp => `<div class="card">
    <div class="row"><h3 style="margin:0">${L(tp === 'expense' ? 'set.expCats' : 'set.incCats')}</h3><button class="btn sm" data-addcat="${tp}">${L('set.addCat')}</button></div>
    <div class="catgrid" style="margin-top:10px">${live('categories').filter(c => c.type === tp).map(c =>
      `<button data-cat="${esc(c.id)}"><span>${esc(c.icon)}</span>${esc(seedName(c))}</button>`).join('')}</div>
  </div>`).join('')}
  <div class="card">
    <h3>${L('set.backup')}</h3>
    <div class="hint" style="margin:0 0 10px">${L('set.backupHint')}</div>
    <div class="actions" style="margin-top:0">
      <button class="btn ${isNative() ? 'hidden' : ''}" id="exportBtn">${L('set.export')}</button>
      <button class="btn" id="importBtn">${L('set.import')}</button>
    </div>
  </div>`;

  $('langSeg').onclick = e => { const b = e.target.closest('[data-lang]'); if (b) { S.prefs.lang = b.dataset.lang; persist(); render(); placeBubble(); } };
  $('themeTgl').onclick = () => { S.prefs.theme = effectiveTheme() === 'dark' ? 'light' : 'dark'; persist(); applyTheme(); render(); };
  $('themeAuto').onchange = e => { S.prefs.theme = e.target.checked ? 'auto' : effectiveTheme(); persist(); applyTheme(); render(); };
  $('defWallet').onchange = e => { S.prefs.defaultWallet = e.target.value; persist(); toast(L('set.walletSaved')); };
  $('bubbleOn').onchange = e => { S.prefs.bubble = e.target.checked; persist(); placeBubble(); };
  $('bubbleReset').onclick = () => { S.prefs.bubblePos = null; S.prefs.bubble = true; persist(); placeBubble(); render(); };
  $('sSave').onclick = saveSyncSettings;
  $('sNow').onclick = () => sync(true);
  $('aiOn').onchange = e => { S.prefs.ai = e.target.checked; persist(); };
  $('openInbox').onclick = openInbox;
  $('addWallet').onclick = () => openWalletForm(null);
  document.querySelectorAll('[data-addcat]').forEach(b => b.onclick = () => openCatForm(null, b.dataset.addcat));
  $('exportBtn').onclick = exportData;
  $('importBtn').onclick = () => $('importFile').click();
  refreshAiStatus();
  if (isNative()) {
    notifStatus().then(on => {
      if (!$('notifState')) return;
      $('notifState').innerHTML = L(on ? 'set.notifOn' : 'set.notifOff');
      $('notifBtn').textContent = L(on ? 'set.settingsBtn' : 'set.enable');
    });
    $('notifBtn').onclick = async () => {
      if (!BankN) return toast(L('set.nativeErr'), 'err');
      try { await BankN.openSettings(); } catch (e) { toast(e.message || L('set.nativeErr'), 'err'); }
    };
  }
}

async function saveSyncSettings() {
  const url = $('sUrl').value.trim(), key = $('sKey').value.trim();
  if (!url && !key) {
    S.sync = {url: '', key: '', serverTs: 0, lastSync: 0, lastError: ''};
    await persist(); setSyncUI(); toast(L('set.disconnected')); return;
  }
  if (!/^https:\/\/script\.google(usercontent)?\.com\//.test(url)) return toast(L('set.badUrl'), 'err');
  if (!key) return toast(L('set.needKey'), 'err');
  if (!navigator.onLine) return toast(L('set.needOnline'), 'err');
  $('loading').classList.remove('hidden');
  try {
    await api({key, action: 'ping'}, url);
    if (url !== S.sync.url) { S.sync.serverTs = 0; TABLES.forEach(t => S[t].forEach(r => r._dirty = 1)); }
    S.sync.url = url; S.sync.key = key; S.sync.lastError = '';
    await persist();
    toast(L('set.connected'));
    await sync(true);
    render();
  } catch (e) { toast(e.message, 'err'); }
  finally { $('loading').classList.add('hidden'); }
}

function exportData() {
  const data = {app: 'personal-finance', version: 1, exportedAt: new Date().toISOString()};
  TABLES.forEach(t => data[t] = S[t].map(r => { const o = {...r}; delete o._dirty; return o; }));
  const a = document.createElement('a');
  a.href = URL.createObjectURL(new Blob([JSON.stringify(data)], {type: 'application/json'}));
  a.download = 'personal-finance-backup-' + today() + '.json';
  document.body.appendChild(a); a.click(); a.remove();
  setTimeout(() => URL.revokeObjectURL(a.href), 5000);
}
$('importFile').onchange = async e => {
  const f = e.target.files[0]; e.target.value = '';
  if (!f) return;
  try {
    const data = JSON.parse(await f.text());
    if (data.app !== 'personal-finance') throw new Error(L('imp.bad'));
    let n = 0;
    TABLES.forEach(t => (data[t] || []).forEach(inc => {
      if (!inc || !inc.id) return;
      const i = S[t].findIndex(r => r.id === inc.id);
      if (i >= 0 && +S[t][i].updatedAt >= +inc.updatedAt) return;
      inc._dirty = 1;
      if (i >= 0) S[t][i] = inc; else S[t].push(inc);
      n++;
    }));
    commit(L('imp.done', {n}));
  } catch (err) { toast(L('imp.fail', {e: err.message}), 'err'); }
};

/* ================= Bank inbox ================= */
function hashStr(str) { let h = 0; for (const c of str) h = (h * 31 + c.codePointAt(0)) | 0; return 'x' + (h >>> 0).toString(36); }
/** The category you chose last time for the same merchant / description. */
function learnedCat(note, type) {
  const key = BankParser.merchantKey(note);
  const hit = key && sortTx(live('transactions')).find(t => t.type === type && t.categoryId && BankParser.merchantKey(t.note) === key);
  return hit ? hit.categoryId : null;
}
function guessCat(note, type) {
  const id = learnedCat(note, type) || BankParser.guessCategory(note, type) || (type === 'income' ? 'c_other_income' : 'c_other_expense');
  const c = byId('categories', id);
  return c && !c.deleted ? id : ((live('categories').find(x => x.type === type) || {}).id || '');
}
function walletForSource(src) {
  const text = [src.pkg, src.title].filter(Boolean).join(' ');
  for (const k of ['momo', 'zalopay', 'shopeepay', 'viettelmoney', 'vnpay']) {
    if (new RegExp(k, 'i').test(text.replace(/\s/g, ''))) {
      const w = live('wallets').find(x => new RegExp(k, 'i').test(x.name.replace(/\s/g, '')));
      if (w) return w.id;
    }
  }
  return defaultWalletId();
}
function addToInbox(src) {
  const full = [src.title, src.text].filter(Boolean).join('\n');
  const p = BankParser.parse(full, {time: src.time});
  if (!p) return false;
  const id = src.id || hashStr(full + '|' + (src.time || ''));
  if (S.inbox.some(i => i.id === id) || S.inboxSeen.includes(id)) return false;
  if (S.inbox.some(i => i.amount === p.amount && i.type === p.type && i.date === p.date && Math.abs((i.time || 0) - (src.time || Date.now())) < 10 * 60 * 1000)) return false;
  S.inbox.unshift({id, ...p, categoryId: guessCat(p.note, p.type), walletId: walletForSource(src), source: src.source || 'paste', time: src.time || Date.now(), raw: full.slice(0, 600)});
  return true;
}
function removeInbox(id) {
  S.inbox = S.inbox.filter(i => i.id !== id);
  S.inboxSeen.push(id); if (S.inboxSeen.length > 800) S.inboxSeen.splice(0, S.inboxSeen.length - 800);
}
function inboxConfirm(id) {
  const it = S.inbox.find(i => i.id === id); if (!it) return;
  upsert('transactions', {type: it.type, amount: it.amount, categoryId: it.categoryId, walletId: it.walletId, toWalletId: '', date: it.date, note: it.note, createdAt: stamp()}, 't');
  removeInbox(id);
}
function draftRow(it, attr, actions) {
  const c = it.type === 'transfer' ? {icon: '🔁', color: '#3b82f6', name: L('transfer')} : catOf(it.categoryId);
  const where = it.type === 'transfer' ? walletName(it.walletId) + ' → ' + walletName(it.toWalletId) : walletName(it.walletId);
  const catLabel = it.type === 'transfer' || it.categoryId ? c.name : L('q.chooseCat');
  return `<div class="ib" ${attr}>
    <div class="tx" style="cursor:default"><div class="ico" style="background:${safeColor(c.color)}1f">${esc(c.icon)}</div>
      <div class="mid"><div class="name">${esc(it.note || c.name)}</div><div class="sub">${esc(catLabel)} · ${esc(where)} · ${fmtDate(it.date)}</div></div>
      <div class="amt ${it.type === 'income' ? 'inc' : it.type === 'transfer' ? 'tr' : ''}">${it.type === 'income' ? '+' : it.type === 'transfer' ? '' : '−'}${fmt(it.amount)}</div></div>
    <div class="ib-act">${actions}</div></div>`;
}
function openInbox() {
  const draw = () => {
    $('ibList').innerHTML = S.inbox.length ? S.inbox.map(it => draftRow(it, `data-ib="${esc(it.id)}"`,
      `<button class="btn sm" data-ibx="skip">${L('skip')}</button><button class="btn sm" data-ibx="edit">${L('edit')}</button><button class="btn sm pri" data-ibx="add">${L('add')}</button>`)).join('')
      : emptyState('📭', L('ib.empty'));
    $('ibAll').classList.toggle('hidden', S.inbox.length < 2);
  };
  openModal(`<h3>${L('ib.title')}</h3>
    <div class="hint" style="margin:-8px 0 12px">${L('ib.hint')}</div>
    <button class="btn pri block hidden" id="ibAll" style="margin-bottom:8px">${L('ib.addAll')}</button>
    <div id="ibList"></div>
    <label class="f">${L('ib.paste')}</label>
    <textarea id="ibPaste" rows="3" placeholder="TK 1903… PS:-85,000VND SD:4,512,300VND ND: HIGHLANDS COFFEE"></textarea>
    <div class="actions"><button class="btn" id="mCancel">${L('close')}</button><button class="btn pri" id="ibParse">${L('ib.read')}</button></div>`);
  draw();
  $('mCancel').onclick = closeModal;
  $('ibAll').onclick = () => { const n = S.inbox.length; S.inbox.slice().forEach(i => inboxConfirm(i.id)); commit(L('tx.addedN', {n})); };
  $('ibParse').onclick = () => {
    const v = $('ibPaste').value.trim(); if (!v) return;
    if (addToInbox({text: v, source: 'paste'})) { $('ibPaste').value = ''; persist(); draw(); render(); }
    else toast(L('ib.none'), 'err');
  };
  $('ibList').onclick = e => {
    const b = e.target.closest('[data-ibx]'); if (!b) return;
    const id = b.closest('[data-ib]').dataset.ib, it = S.inbox.find(i => i.id === id); if (!it) return;
    if (b.dataset.ibx === 'skip') { removeInbox(id); persist(); draw(); render(); }
    else if (b.dataset.ibx === 'add') { inboxConfirm(id); persist(); draw(); render(); setSyncUI(); scheduleSync(); toast(L('tx.added')); }
    else openTxForm(null, null, it);
  };
}

/* Android app: bank notifications + on-device AI */
let BankN = null, LocalAI = null, Speech = null, AppP = null, Splash = null;
function initNative() {
  if (!isNative() || typeof window.Capacitor.registerPlugin !== 'function') return;
  const reg = n => window.Capacitor.registerPlugin(n);
  BankN = reg('BankNotifications'); LocalAI = reg('LocalAI'); Speech = reg('Speech');
  AppP = reg('App'); Splash = reg('SplashScreen');
  // Android back (button or edge swipe): close the sheet → back to Home → leave the app running in the background
  AppP.addListener('backButton', () => { if (!handleBack()) AppP.minimizeApp().catch(() => {}); }).catch(() => {});
  BankN.addListener('notification', () => pullNative()).catch(() => {});
  document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'visible') pullNative(); });
  pullNative();
}
async function pullNative() {
  if (!BankN) return;
  try {
    const {items = []} = await BankN.getPending();
    if (!items.length) return;
    let n = 0;
    items.forEach(it => { if (addToInbox({id: 'n:' + it.id, title: it.title, text: it.text, time: it.time, pkg: it.pkg, source: 'android'})) n++; });
    await BankN.remove({ids: items.map(i => i.id)});
    if (n) { persist(); if ($('modal').classList.contains('hidden')) render(); toast(L('ib.newN', {n})); }
  } catch (e) { /* plugin not available */ }
}
async function notifStatus() { if (!BankN) return null; try { return (await BankN.isEnabled()).enabled; } catch (e) { return null; } }
async function refreshAiStatus() {
  const nano = $('aiNano'), cloud = $('aiCloud'), dl = $('nanoDl');
  if (!nano) return;
  if (!LocalAI) nano.textContent = L('ai.androidOnly');
  else {
    let st = 'unavailable';
    try { st = (await LocalAI.status()).status; } catch (e) { /* not supported */ }
    if (!$('aiNano')) return;
    nano.innerHTML = {available: `<b class="inc">${L('ai.ready')}</b>`, downloadable: L('ai.notDl'), downloading: L('ai.dling'), unavailable: L('ai.unsupported')}[st];
    dl.classList.toggle('hidden', st !== 'downloadable');
    dl.onclick = async () => { try { await LocalAI.download(); toast(L('ai.dlStarted')); setTimeout(refreshAiStatus, 4000); } catch (e) { toast(e.message, 'err'); } };
  }
  if (!syncReady()) cloud.textContent = L('ai.needSync');
  else if (!navigator.onLine) cloud.textContent = L('ai.offline');
  else {
    try {
      const r = await api({key: S.sync.key, action: 'aiStatus'});
      if ($('aiCloud')) cloud.innerHTML = r.configured ? `<b class="inc">${L('ai.ready')}</b> · ${esc(r.model)}` : L('ai.needKey');
    } catch (e) { if ($('aiCloud')) cloud.textContent = L('ai.updateGs'); }
  }
}

/* ================= Quick add ================= */
let quickPending = [];       // items shown in the preview sheet
let quickSource = 'offline';
const SR = window.SpeechRecognition || window.webkitSpeechRecognition;
const canVoice = () => !!(Speech || (SR && !isNative()));
const quickDay = () => tab === 'activity' && actView === 'calendar' ? selDay : null;

function quickCtx() {
  return {
    today: today(), defaultWallet: defaultWalletId(), learn: learnedCat,
    wallets: live('wallets').map(w => ({id: w.id, name: seedName(w)})),
    categories: live('categories').map(c => ({id: c.id, name: seedName(c), type: c.type}))
  };
}
function aiPrompt(text) {
  const cats = t => live('categories').filter(c => c.type === t).map(c => seedName(c)).join(', ');
  return `You turn a short note about money (Vietnamese or English) into transactions for a personal finance app.
Today is ${today()} (${DATE_TXT.en.wdLong[new Date().getDay()]}). Currency: VND. "k", "nghìn", "ngàn" = x1,000. "tr", "triệu", "củ" = x1,000,000. "1tr2" = 1,200,000.
Expense categories: ${cats('expense')}.
Income categories: ${cats('income')}.
Wallets: ${live('wallets').map(w => seedName(w)).join(', ')}. If no wallet is mentioned, use "${walletName(defaultWalletId())}".
Rules: one item per amount spent or received. If the user paid only a share of a bill, use the user's share. Moving money between the user's own wallets is type "transfer" with "wallet" (from) and "toWallet" (to). "date" is YYYY-MM-DD; resolve words like "yesterday", "hôm qua", "thứ 7". "note" is a short description in the user's own words and language. Pick "category" exactly from the lists above.
Answer with JSON only, no explanation:
{"items":[{"type":"expense|income|transfer","amount":0,"category":"","wallet":"","toWallet":"","date":"YYYY-MM-DD","note":""}]}
Note: «${String(text).replace(/[«»]/g, '').slice(0, 500)}»`;
}
function extractJson(text) {
  const m = String(text || '').match(/\{[\s\S]*\}/);
  try { return m ? JSON.parse(m[0]) : null; } catch (e) { return null; }
}
/** Validate AI output and map names → ids (accepts English or Vietnamese names). */
function mapAiItems(obj) {
  const items = obj && Array.isArray(obj.items) ? obj.items : [];
  const norm = x => BankParser.fold(String(x || '')).toLowerCase().trim();
  const names = r => [norm(r.name), norm(seedName(r))];
  const findBy = (list, name) => {
    const n = norm(name); if (!n) return null;
    return list.find(x => names(x).includes(n)) || list.find(x => names(x).some(k => k.includes(n) || n.includes(k)));
  };
  return items.map(it => {
    let type = ['expense', 'income', 'transfer'].includes(it.type) ? it.type : 'expense';
    const amount = typeof it.amount === 'number' ? Math.round(it.amount) : QuickParser.amountOf(String(it.amount || '').replace(/[^\d.,]/g, ''), '');
    const note = String(it.note || '').slice(0, 140);
    const wallet = findBy(live('wallets'), it.wallet);
    const toWallet = type === 'transfer' ? findBy(live('wallets'), it.toWallet) : null;
    if (type === 'transfer' && (!toWallet || (wallet && wallet.id === toWallet.id))) type = 'expense';
    const cat = type === 'transfer' ? null : findBy(live('categories').filter(c => c.type === type), it.category);
    return {
      type, amount, note,
      categoryId: type === 'transfer' ? '' : (cat ? cat.id : guessCat(note, type)),
      walletId: wallet ? wallet.id : defaultWalletId(), toWalletId: type === 'transfer' ? toWallet.id : '',
      date: /^\d{4}-\d{2}-\d{2}$/.test(it.date || '') ? it.date : today()
    };
  }).filter(i => i.amount > 0);
}
/** Try on-device Gemini Nano first, then online Gemini (through your Apps Script). */
async function aiParse(text) {
  const prompt = aiPrompt(text);
  if (LocalAI) {
    try {
      if ((await LocalAI.status()).status === 'available') {
        const items = mapAiItems(extractJson((await LocalAI.generate({prompt})).text));
        if (items.length) return {items, source: 'nano'};
      }
    } catch (e) { /* fall through to online */ }
  }
  if (syncReady() && navigator.onLine) {
    try {
      const r = await api({key: S.sync.key, action: 'ai', prompt});
      const items = mapAiItems(r.result);
      if (items.length) return {items, source: 'cloud'};
    } catch (e) { toast(e.message, 'err'); }
  }
  return null;
}

/** Transactions you repeat often (same category, wallet, amount and description). */
function frequentTx(limit = 6) {
  const since = shiftMonth(ym(today()), -4) + '-01';
  const groups = new Map();
  // group by what it is (type + category + description); the chip repeats the most recent one
  sortTx(live('transactions')).forEach(t => {
    if (t.type === 'transfer' || t.date < since) return;
    const key = [t.type, t.categoryId, BankParser.merchantKey(t.note)].join('|');
    const g = groups.get(key) || {t, n: 0};
    g.n++; groups.set(key, g);
  });
  return [...groups.values()].filter(g => g.n >= 2).sort((a, b) => b.n - a.n).slice(0, limit).map(g => g.t);
}
/** Expense categories ordered by how often you use them. */
function topCategories(limit = 8) {
  const count = {};
  live('transactions').forEach(t => { if (t.type === 'expense') count[t.categoryId] = (count[t.categoryId] || 0) + 1; });
  return live('categories').filter(c => c.type === 'expense').sort((a, b) => (count[b.id] || 0) - (count[a.id] || 0)).slice(0, limit);
}

/** Switch between "Quick" (type / say / one tap) and "Manual" (the full form) at the top of the add sheet. */
function modeSeg(cur) {
  return `<div class="seg qmode" id="qMode">
    <button type="button" data-qm="quick" class="${cur === 'quick' ? 'on' : ''}">⚡ ${L('q.modeQuick')}</button>
    <button type="button" data-qm="manual" class="${cur === 'manual' ? 'on' : ''}">✏️ ${L('q.modeManual')}</button></div>`;
}
function bindModeSeg() {
  $('qMode').onclick = e => {
    const b = e.target.closest('[data-qm]'); if (!b || b.classList.contains('on')) return;
    S.prefs.quickMode = b.dataset.qm; persist();                  // remembered for next time
    if (b.dataset.qm === 'quick') return openQuickSheet({mode: 'quick'});
    // carry what was typed over to the form
    const text = $('quickIn') ? $('quickIn').value.trim() : '';
    let draft = null;
    if (text) { const it = QuickParser.parse(text, quickCtx()).items[0]; draft = it ? {...it} : {note: text}; }
    openTxForm(null, quickDay(), draft, {quick: true});
  };
}

/** The add sheet. Quick mode: type/say a note, repeat a frequent transaction in one tap, or pick a category.
    Manual mode: the full form. The last mode used is remembered. */
function openQuickSheet(opts = {}) {
  const mode = opts.voice ? 'quick' : (opts.mode || S.prefs.quickMode || 'quick');
  if (mode === 'manual') return openTxForm(null, quickDay(), null, {quick: true});
  const freq = frequentTx();
  openModal(`<h3>${L('q.title')}</h3>
    ${modeSeg('quick')}
    <form class="quick" id="quickForm" autocomplete="off">
      <span class="q-ico">${svg('spark')}</span>
      <input id="quickIn" placeholder="${L('q.ph')}" enterkeyhint="send" aria-label="${L('q.title')}">
      ${canVoice() ? `<button type="button" class="q-btn mic" id="micBtn" aria-label="${L('q.voice')}">${svg('mic')}</button>` : ''}
      <button type="submit" class="q-btn send" aria-label="${L('q.send')}">${svg('send')}</button>
    </form>
    <div class="hint" style="margin:-6px 2px 4px">${L(canVoice() ? 'q.hint' : 'q.hintNoVoice')}</div>
    ${freq.length ? `<label class="f">${L('q.repeat')}</label>
      <div class="qchips">${freq.map(t => { const c = catOf(t.categoryId);
        return `<button type="button" class="qchip" data-rep="${esc(t.id)}"><span>${esc(c.icon)}</span>${esc((t.note || c.name).slice(0, 18))} · <b>${fmtShort(t.amount)}</b></button>`; }).join('')}</div>` : ''}
    <label class="f">${L('q.byCat')}</label>
    <div class="catgrid" id="qCats">${topCategories().map(c => `<button type="button" data-qcat="${esc(c.id)}"><span>${esc(c.icon)}</span>${esc(seedName(c))}</button>`).join('')}</div>`);
  bindModeSeg();
  $('quickForm').onsubmit = e => { e.preventDefault(); processQuick($('quickIn').value); };
  if ($('micBtn')) $('micBtn').onclick = startVoice;
  $('qCats').onclick = e => { const b = e.target.closest('[data-qcat]'); if (b) openTxForm(null, quickDay(), {type: 'expense', categoryId: b.dataset.qcat}, {quick: true}); };
  document.querySelectorAll('.qchip').forEach(b => b.onclick = e => { e.stopPropagation(); repeatTx(b.dataset.rep); });
  if (opts.voice && canVoice()) startVoice(); else $('quickIn').focus();
}
/** One tap: add the same transaction again today, with Undo. */
function repeatTx(id) {
  const t = byId('transactions', id); if (!t) return;
  const rec = upsert('transactions', {type: t.type, amount: t.amount, categoryId: t.categoryId, walletId: t.walletId, toWalletId: '', note: t.note, date: today(), createdAt: stamp()}, 't');
  commit(L('q.addedOne', {x: (t.note || catOf(t.categoryId).name) + ' ' + fmtShort(t.amount)}),
    {label: L('undo'), fn: () => { softDelete('transactions', rec.id); commit(); }});
}

async function processQuick(text) {
  text = String(text || '').trim();
  const form = $('quickForm');
  if (!text || (form && form.classList.contains('busy'))) return;
  if (form) form.classList.add('busy');
  try {
    const local = QuickParser.parse(text, quickCtx());
    let items = local.items, source = 'offline';
    if (local.confidence !== 'high' && S.prefs.ai !== false) {
      const ai = await aiParse(text);
      if (ai) { items = ai.items; source = ai.source; }
    }
    if (!items.length) { openTxForm(null, null, {note: text}); toast(L('q.noAmount'), 'err'); return; }
    quickPending = items.map((it, i) => ({...it, _qid: 'q' + Date.now() + i}));
    quickSource = source;
    openQuickPreview();
  } finally { if (form) form.classList.remove('busy'); }
}
function openQuickPreview() {
  const n = quickPending.length;
  openModal(`<h3>${L('q.addN', {n})}</h3>
    <span class="badge">${L('q.' + quickSource)}</span>
    <div id="qpList" style="margin-top:8px">${quickPending.map(it => draftRow(it, `data-q="${esc(it._qid)}"`,
      `<button class="btn sm" data-qx="del">${L('remove')}</button><button class="btn sm" data-qx="edit">${L('edit')}</button>`)).join('')}</div>
    <div class="actions"><button class="btn" id="mCancel">${L('cancel')}</button><button class="btn pri" id="qpSave">${L(n > 1 ? 'saveAll' : 'save')}</button></div>`);
  $('mCancel').onclick = () => { quickPending = []; closeModal(); };
  $('qpSave').onclick = () => {
    const ids = [];
    quickPending.forEach(it => {
      const {_qid, ...tx} = it;
      if (tx.type !== 'transfer' && !tx.categoryId) tx.categoryId = guessCat(tx.note, tx.type);
      ids.push(upsert('transactions', {...tx, createdAt: stamp()}, 't').id);
    });
    quickPending = [];
    commit(L('tx.addedN', {n: ids.length}), {label: L('undo'), fn: () => { ids.forEach(id => softDelete('transactions', id)); commit(); }});
  };
  $('qpList').onclick = e => {
    const b = e.target.closest('[data-qx]'); if (!b) return;
    const id = b.closest('[data-q]').dataset.q, it = quickPending.find(q => q._qid === id);
    if (b.dataset.qx === 'del') { quickPending = quickPending.filter(q => q._qid !== id); if (quickPending.length) openQuickPreview(); else closeModal(); }
    else openTxForm(null, null, it);
  };
}
async function startVoice() {
  const btn = $('micBtn'), input = $('quickIn');
  if (!btn || !input) return;
  if (Speech) {                                   // Android app: the system speech recognizer
    btn.classList.add('rec');
    try {
      const {text = ''} = await Speech.listen({lang: lang() === 'vi' ? 'vi-VN' : 'en-US', prompt: L('q.ph')});
      if (text && $('quickIn')) { $('quickIn').value = text; processQuick(text); }
    } catch (e) { toast(L('q.voiceErr', {e: e.message || e}), 'err'); }
    finally { if ($('micBtn')) $('micBtn').classList.remove('rec'); }
    return;
  }
  if (!SR) return;
  const rec = new SR();
  rec.lang = lang() === 'vi' ? 'vi-VN' : 'en-US'; rec.interimResults = true; rec.maxAlternatives = 1;
  btn.classList.add('rec'); input.placeholder = L('q.listening');
  rec.onresult = e => { input.value = [...e.results].map(r => r[0].transcript).join(''); };
  rec.onerror = e => { if (e.error !== 'no-speech' && e.error !== 'aborted') toast(L('q.voiceErr', {e: e.error}), 'err'); };
  rec.onend = () => { btn.classList.remove('rec'); input.placeholder = L('q.ph'); if (input.value.trim()) processQuick(input.value); };
  try { rec.start(); } catch (e) { btn.classList.remove('rec'); }
}

/* ================= Floating quick-add bubble =================
   Drag anywhere; on release it sticks to the nearest side edge and its position is saved.
   Tap → quick-add sheet. Hold (0.45 s) → quick add by voice. Dimmed unless pressed.
   Kept a little away from the screen edge so it doesn't fight Android's edge-swipe "back" gesture. */
const BUBBLE = 60, EDGE = 14;
function bubbleBounds() {
  const top = 90 + (parseInt(getComputedStyle(document.documentElement).getPropertyValue('--sat')) || 0);
  return {top, bottom: window.innerHeight - BUBBLE - 100};
}
function placeBubble() {
  const b = $('bubble');
  if (S.prefs.bubble === false) { b.classList.add('hidden'); return; }
  b.classList.remove('hidden');
  const pos = S.prefs.bubblePos || {side: 'right', y: 0.62};
  const {top, bottom} = bubbleBounds();
  const x = pos.side === 'left' ? EDGE : window.innerWidth - BUBBLE - EDGE;
  const y = Math.min(bottom, Math.max(top, pos.y * window.innerHeight));
  b.style.transform = `translate(${x}px, ${y}px)`;
  b.dataset.x = x; b.dataset.y = y;
  b.setAttribute('aria-label', L('q.title'));
}
function initBubble() {
  const b = $('bubble');
  b.innerHTML = svg('plus');
  let sx, sy, ox, oy, moved, pressTimer, longPressed, active = false;
  b.addEventListener('pointerdown', e => {
    active = true; moved = false; longPressed = false;
    sx = e.clientX; sy = e.clientY; ox = +b.dataset.x; oy = +b.dataset.y;
    b.setPointerCapture(e.pointerId); b.classList.add('active');
    pressTimer = setTimeout(() => { if (!moved) { longPressed = true; b.classList.remove('active'); if (navigator.vibrate) navigator.vibrate(15); openQuickSheet({voice: true}); } }, 450);
  });
  b.addEventListener('pointermove', e => {
    if (!active) return;
    const dx = e.clientX - sx, dy = e.clientY - sy;
    if (!moved && Math.hypot(dx, dy) < 8) return;
    if (!moved) { moved = true; clearTimeout(pressTimer); b.classList.add('dragging'); }
    const x = Math.min(window.innerWidth - BUBBLE, Math.max(0, ox + dx)), y = Math.min(window.innerHeight - BUBBLE, Math.max(0, oy + dy));
    b.style.transform = `translate(${x}px, ${y}px)`; b.dataset.x = x; b.dataset.y = y;
  });
  const end = () => {
    if (!active) return;
    active = false; clearTimeout(pressTimer); b.classList.remove('dragging', 'active');
    if (moved) {
      const side = +b.dataset.x + BUBBLE / 2 < window.innerWidth / 2 ? 'left' : 'right';
      S.prefs.bubblePos = {side, y: +b.dataset.y / window.innerHeight};
      persist(); placeBubble();
    } else if (!longPressed) openQuickSheet();
  };
  b.addEventListener('pointerup', end);
  b.addEventListener('pointercancel', end);
  window.addEventListener('resize', placeBubble);
  placeBubble();
}

/* ================= Modals & forms ================= */
let modalCloseTimer = null;
function openModal(html) {
  clearTimeout(modalCloseTimer);
  const m = $('modal'), sh = $('modalBody');
  m.classList.remove('closing');
  sh.style.transform = ''; sh.innerHTML = html; sh.scrollTop = 0;
  m.classList.remove('hidden'); document.body.classList.add('modal-open');
}
function closeModal() {
  const m = $('modal'), sh = $('modalBody');
  if (m.classList.contains('hidden') || m.classList.contains('closing')) return;
  document.body.classList.remove('modal-open');
  if (document.activeElement && document.activeElement.blur) document.activeElement.blur();   // hide the keyboard
  sh.style.transform = ''; m.classList.add('closing');                                         // slide down
  modalCloseTimer = setTimeout(() => { m.classList.add('hidden'); m.classList.remove('closing'); sh.innerHTML = ''; }, 240);
}
const modalOpen = () => !$('modal').classList.contains('hidden') && !$('modal').classList.contains('closing');

/** Bottom sheets: drag down (from the top of the sheet's content) to close. */
function initSheetDrag() {
  const sh = $('modalBody');
  let y0 = null, x0 = 0, dy = 0, t0 = 0, dragging = false;
  sh.addEventListener('touchstart', e => {
    y0 = null;
    if (e.touches.length !== 1 || e.target.closest('input, textarea, select')) return;
    y0 = e.touches[0].clientY; x0 = e.touches[0].clientX; dy = 0; dragging = false;
  }, {passive: true});
  sh.addEventListener('touchmove', e => {
    if (y0 === null) return;
    const p = e.touches[0], d = p.clientY - y0, dx = p.clientX - x0;
    if (!dragging) {
      if (Math.abs(d) < 8 && Math.abs(dx) < 8) return;
      if (d > 0 && sh.scrollTop <= 0 && d > Math.abs(dx)) { dragging = true; y0 = p.clientY; t0 = Date.now(); sh.classList.add('dragging'); }
      else { y0 = null; return; }                 // a normal scroll / horizontal swipe
    }
    dy = Math.max(0, p.clientY - y0);
    sh.style.transform = `translateY(${dy}px)`;
    e.preventDefault();
  }, {passive: false});
  const end = () => {
    if (y0 === null) return;
    y0 = null;
    if (!dragging) return;
    dragging = false; sh.classList.remove('dragging');
    const fast = dy / Math.max(1, Date.now() - t0) > 0.5;
    if (dy > Math.min(120, sh.offsetHeight * 0.25) || (fast && dy > 30)) closeModal();
    else sh.style.transform = '';
  };
  sh.addEventListener('touchend', end);
  sh.addEventListener('touchcancel', end);
}

/** Android back gesture / back button: close the open sheet, then go back to Home. false = nothing left to close. */
function handleBack() {
  if (modalOpen()) { closeModal(); return true; }
  if (tab !== 'home') { go('home'); return true; }
  return false;
}
/** In the browser / installed web app the back gesture is a history "pop": keep one entry above the start page. */
function initBackWeb() {
  if (isNative()) return;
  history.replaceState({pf: 'root'}, '');
  history.pushState({pf: 'app'}, '');
  window.addEventListener('popstate', () => {
    if (handleBack()) history.pushState({pf: 'app'}, '');
    else history.back();                          // nothing to close: leave the app
  });
}
function walletOpts(sel) { return live('wallets').map(w => `<option value="${esc(w.id)}" ${w.id === sel ? 'selected' : ''}>${esc(w.icon)} ${esc(seedName(w))}</option>`).join(''); }
function actionsHtml(isEdit) {
  return `<div class="actions">${isEdit ? `<button class="btn danger" id="mDel">${L('delete')}</button>` : ''}
    <button class="btn" id="mCancel">${L('cancel')}</button><button class="btn pri" id="mSave">${L('save')}</button></div>`;
}
function bindActions(onSave, onDelete) {
  $('mCancel').onclick = closeModal;
  $('mSave').onclick = onSave;
  const b = $('mDel'); if (!b || !onDelete) return;
  b.onclick = () => { // tap twice to avoid accidental deletes
    if (b.dataset.armed) { onDelete(); return; }
    b.dataset.armed = '1'; b.textContent = L('tapAgain');
    setTimeout(() => { delete b.dataset.armed; b.textContent = L('delete'); }, 3000);
  };
}
function emojiPicker(id, val) {
  return `<input id="${id}" value="${esc(val)}" maxlength="8" style="width:72px;text-align:center;font-size:22px">
    <div class="emojis" data-for="${id}">${EMOJIS.map(e => `<button type="button">${e}</button>`).join('')}</div>`;
}

function openTxForm(t, defDate, draft, o = {}) {
  const wallets = live('wallets');
  if (!wallets.length) { toast(L('tx.needWallet'), 'err'); go('settings'); return; }
  const isEdit = !!t;
  const d = draft || {};
  const s = {type: t ? t.type : (d.type || 'expense'), categoryId: t ? t.categoryId : (d.categoryId || '')};
  const w0 = d.walletId || defaultWalletId();
  const w1 = (wallets.find(w => w.id !== w0) || wallets[0]).id;
  openModal(`<h3>${L(isEdit ? 'tx.edit' : o.quick ? 'q.title' : draft && draft.amount ? 'tx.review' : 'tx.new')}</h3>
    ${o.quick && !isEdit ? modeSeg('manual') : ''}
    <div class="seg" id="tType">${['expense', 'income', 'transfer'].map(k => `<button type="button" data-type="${k}">${L(k === 'income' ? 'income' : k)}</button>`).join('')}</div>
    <label class="f">${L('tx.amount', {c: CURRENCY})}</label>
    <input id="tAmt" class="money" inputmode="numeric" placeholder="0" value="${moneyStr(t ? t.amount : d.amount)}">
    <div id="tCatWrap"><label class="f">${L('tx.category')}</label><div class="catgrid" id="tCats"></div></div>
    <label class="f" id="tWalletLbl">${L('tx.wallet')}</label><select id="tWallet">${walletOpts(t ? t.walletId : w0)}</select>
    <div id="tToWrap"><label class="f">${L('tx.to')}</label><select id="tTo">${walletOpts(t && t.toWalletId ? t.toWalletId : (d.toWalletId || w1))}</select></div>
    <label class="f">${L('tx.date')}</label><input id="tDate" type="date" value="${t ? t.date : (d.date || defDate || today())}">
    <label class="f">${L('tx.note')}</label><input id="tNote" maxlength="500" placeholder="${L('tx.optional')}" value="${esc(t ? t.note : (d.note || ''))}">
    ${actionsHtml(isEdit)}`);
  bindMoney($('tAmt'));
  if ($('qMode')) bindModeSeg();
  const refresh = () => {
    $('tType').querySelectorAll('button').forEach(b => b.classList.toggle('on', b.dataset.type === s.type));
    const tr = s.type === 'transfer';
    $('tCatWrap').classList.toggle('hidden', tr);
    $('tToWrap').classList.toggle('hidden', !tr);
    $('tWalletLbl').textContent = L(tr ? 'tx.from' : 'tx.wallet');
    const cats = live('categories').filter(c => c.type === s.type);
    if (!tr && !cats.some(c => c.id === s.categoryId)) s.categoryId = cats[0] ? cats[0].id : '';
    $('tCats').innerHTML = cats.map(c => `<button type="button" data-pick="${esc(c.id)}" class="${c.id === s.categoryId ? 'on' : ''}"><span>${esc(c.icon)}</span>${esc(seedName(c))}</button>`).join('')
      || `<div class="muted">${L('tx.noCats')}</div>`;
  };
  $('tType').onclick = e => { const b = e.target.closest('[data-type]'); if (b) { s.type = b.dataset.type; refresh(); } };
  $('tCats').onclick = e => { const b = e.target.closest('[data-pick]'); if (b) { s.categoryId = b.dataset.pick; refresh(); } };
  refresh();
  if (!isEdit && !$('tAmt').value) $('tAmt').focus();
  bindActions(() => {
    const tr = s.type === 'transfer';
    const tx = {
      id: t ? t.id : '', createdAt: t ? t.createdAt : stamp(), type: s.type, amount: parseMoney($('tAmt').value),
      categoryId: tr ? '' : s.categoryId, walletId: $('tWallet').value, toWalletId: tr ? $('tTo').value : '',
      date: $('tDate').value, note: $('tNote').value.trim()
    };
    if (!(tx.amount > 0)) return toast(L('tx.needAmount'), 'err');
    if (!tr && !tx.categoryId) return toast(L('tx.needCat'), 'err');
    if (tr && tx.walletId === tx.toWalletId) return toast(L('tx.sameWallet'), 'err');
    if (!/^\d{4}-\d{2}-\d{2}$/.test(tx.date)) return toast(L('tx.needDate'), 'err');
    upsert('transactions', tx, 't');
    if (draft && draft.id) removeInbox(draft.id);
    const fromQuick = draft && draft._qid;
    if (fromQuick) quickPending = quickPending.filter(q => q._qid !== draft._qid);
    commit(L(isEdit ? 'tx.updated' : 'tx.added'));
    if (fromQuick && quickPending.length) openQuickPreview();
  }, isEdit && (() => { softDelete('transactions', t.id); commit(L('tx.deleted')); }));
}

function openWalletForm(w) {
  openModal(`<h3>${L(w ? 'w.edit' : 'w.new')}</h3>
    <label class="f">${L('w.name')}</label><input id="wName" maxlength="40" placeholder="${L('w.namePh')}" value="${esc(w ? seedName(w) : '')}">
    <label class="f">${L('w.opening', {c: CURRENCY})}</label><input id="wInit" class="money" data-neg="1" placeholder="0" value="${w && w.initial ? (w.initial < 0 ? '-' : '') + moneyStr(Math.abs(w.initial)) : ''}">
    <div class="hint">${L('w.openingHint')}</div>
    <label class="f">${L('w.icon')}</label>${emojiPicker('wIcon', w ? w.icon : '💳')}
    ${actionsHtml(!!w)}`);
  bindMoney($('wInit'));
  bindActions(() => {
    let name = $('wName').value.trim();
    if (!name) return toast(L('w.needName'), 'err');
    if (w && name === seedName(w)) name = w.name;            // unchanged seed name keeps following the language
    if (live('wallets').some(x => (x.name === name || seedName(x) === name) && (!w || x.id !== w.id))) return toast(L('w.dup'), 'err');
    upsert('wallets', {id: w ? w.id : '', name, initial: parseMoney($('wInit').value), icon: $('wIcon').value.trim() || '💳'}, 'w');
    commit(L('w.saved'));
  }, w && (() => {
    if (live('transactions').some(t => t.walletId === w.id || t.toWalletId === w.id)) return toast(L('w.inUse'), 'err');
    softDelete('wallets', w.id); commit(L('w.deleted'));
  }));
}

function openCatForm(c, type) {
  const s = {type: c ? c.type : (type || 'expense')};
  const used = c && live('transactions').some(t => t.categoryId === c.id);
  openModal(`<h3>${L(c ? 'c.edit' : 'c.new')}</h3>
    <div class="seg" id="cType">${['expense', 'income'].map(k => `<button type="button" data-type="${k}">${L(k === 'expense' ? 'expense' : 'income')}</button>`).join('')}</div>
    ${used ? `<div class="hint">${L('c.locked')}</div>` : ''}
    <label class="f">${L('c.name')}</label><input id="cName" maxlength="30" value="${esc(c ? seedName(c) : '')}">
    <label class="f">${L('w.icon')}</label>${emojiPicker('cIcon', c ? c.icon : '📦')}
    <label class="f">${L('c.color')}</label><input id="cColor" type="color" value="${safeColor(c ? c.color : '#6d5dfc')}">
    ${actionsHtml(!!c)}`);
  const refresh = () => $('cType').querySelectorAll('button').forEach(b => b.classList.toggle('on', b.dataset.type === s.type));
  $('cType').onclick = e => { const b = e.target.closest('[data-type]'); if (b && !used) { s.type = b.dataset.type; refresh(); } };
  refresh();
  bindActions(() => {
    let name = $('cName').value.trim();
    if (!name) return toast(L('c.needName'), 'err');
    if (c && name === seedName(c)) name = c.name;
    if (live('categories').some(x => (x.name === name || seedName(x) === name) && (!c || x.id !== c.id))) return toast(L('c.dup'), 'err');
    const rec = upsert('categories', {id: c ? c.id : '', name, type: s.type, icon: $('cIcon').value.trim() || '📦', color: $('cColor').value}, 'c');
    if (rec.type === 'income') live('budgets').filter(b => b.categoryId === rec.id).forEach(b => softDelete('budgets', b.id));
    commit(L('c.saved'));
  }, c && (() => {
    if (used) return toast(L('c.inUse'), 'err');
    live('budgets').filter(b => b.categoryId === c.id).forEach(b => softDelete('budgets', b.id));
    softDelete('categories', c.id); commit(L('c.deleted'));
  }));
}

function openBudgetForm(b) {
  const usedCats = live('budgets').filter(x => !b || x.id !== b.id).map(x => x.categoryId);
  const cats = live('categories').filter(c => c.type === 'expense' && !usedCats.includes(c.id));
  if (!cats.length) { toast(L('b.allSet'), 'err'); return; }
  openModal(`<h3>${L(b ? 'b.edit' : 'b.new')}</h3>
    <label class="f">${L('b.cat')}</label>
    <select id="bCat">${cats.map(c => `<option value="${esc(c.id)}" ${b && b.categoryId === c.id ? 'selected' : ''}>${esc(c.icon)} ${esc(seedName(c))}</option>`).join('')}</select>
    <label class="f">${L('b.limit', {c: CURRENCY})}</label><input id="bLimit" class="money" inputmode="numeric" placeholder="0" value="${moneyStr(b && b.limit)}">
    ${actionsHtml(!!b)}`);
  bindMoney($('bLimit'));
  bindActions(() => {
    const limit = parseMoney($('bLimit').value);
    if (!(limit > 0)) return toast(L('b.needLimit'), 'err');
    upsert('budgets', {id: b ? b.id : '', categoryId: $('bCat').value, limit}, 'b');
    commit(L('b.saved'));
  }, b && (() => { softDelete('budgets', b.id); commit(L('b.deleted')); }));
}

/* ================= Events ================= */
$('prevM').onclick = () => { curMonth = shiftMonth(curMonth, -1); render(); };
$('nextM').onclick = () => { curMonth = shiftMonth(curMonth, 1); render(); };
$('monthLabel').onclick = openMonthPicker;
$('fab').onclick = () => openQuickSheet();
initSheetDrag();
$('fab').innerHTML = svg('plus');
$('syncBtn').onclick = () => syncReady() ? sync(true) : go('settings');
$('modal').addEventListener('click', e => {
  if (e.target.id === 'modal') return closeModal();
  const eb = e.target.closest('.emojis button');
  if (eb) $(eb.parentElement.dataset.for).value = eb.textContent;
});
document.addEventListener('click', e => {
  if (e.target.closest('#modal')) return;
  const el = e.target.closest('[data-inbox],[data-day],[data-goto],[data-tab],[data-tx],[data-wallet],[data-cat],[data-budget],[data-rep]');
  if (!el) return;
  const d = el.dataset;
  if (d.inbox) openInbox();
  else if (d.day) { selDay = d.day; renderCal($('actBody'), true); }
  else if (d.goto) { const [t, sub] = d.goto.split(':'); if (t === 'activity') actView = sub; if (t === 'insights') insView = sub; go(t); }
  else if (d.tab) go(d.tab);
  else if (d.tx) openTxForm(byId('transactions', d.tx));
  else if (d.wallet) openWalletForm(byId('wallets', d.wallet));
  else if (d.cat) openCatForm(byId('categories', d.cat));
  else if (d.budget) openBudgetForm(byId('budgets', d.budget));
  else if (d.rep) { repType = d.rep; render(); }
});
window.addEventListener('online', () => { setSyncUI(); sync(false); });
window.addEventListener('offline', setSyncUI);
document.addEventListener('visibilitychange', () => {
  if (document.visibilityState !== 'visible') return;
  applyTheme(); sync(false);
  if (tab === 'settings' && !modalOpen()) render();   // e.g. back from Android's notification-access screen
});
setInterval(() => sync(false), 5 * 60 * 1000);

/* ================= Start-up ================= */
let booted = false;
function hideBoot() {
  if (booted) return;
  booted = true;
  const b = $('boot');
  if (b) { b.classList.add('out'); setTimeout(() => b.remove(), 300); }
  if (Splash) Splash.hide().catch(() => {});
}
setTimeout(hideBoot, 4000);                      // never get stuck on the launch screen

(async function init() {
  try {
    const saved = await idb.get('state');
    if (saved) {
      S = Object.assign(S, saved);
      S.sync = Object.assign({url: '', key: '', serverTs: 0, lastSync: 0, lastError: ''}, saved.sync);
      S.prefs = Object.assign({...DEFAULT_PREFS}, saved.prefs);
      if (S.prefs.theme === 'system') S.prefs.theme = 'auto';
      S.inbox = saved.inbox || []; S.inboxSeen = saved.inboxSeen || [];
    }
  } catch (e) { toast(e.message, 'err'); }
  ensureSeed();
  if (window.PFDemo && PFDemo.active && !S.demoSeeded) PFDemo.seed({S, upsert, stamp});
  if (window.PFDemo && PFDemo.active && new Date().getDate() < 8) curMonth = shiftMonth(curMonth, -1);   // early in the month: show a full month
  applyTheme();
  persist();
  render();
  initBubble();
  if (window.PFDemo && PFDemo.active) toast(L('demo.hint'));
  if (navigator.storage && navigator.storage.persist) navigator.storage.persist().catch(() => {});
  // Shared from another app (Android share sheet → "Finance"): read it as a bank message
  const q = new URLSearchParams(location.search);
  if (q.get('share_text') || q.get('share_title')) {
    const ok = addToInbox({title: q.get('share_title') || '', text: q.get('share_text') || '', source: 'share'});
    history.replaceState(null, '', location.pathname);
    persist(); render();
    if (ok) openInbox(); else toast(L('ib.shareNone'), 'err');
  }
  try { initNative(); } catch (e) { console.error(e); }
  initBackWeb();
  requestAnimationFrame(() => requestAnimationFrame(hideBoot));   // after the first real frame is painted
  if ('serviceWorker' in navigator && location.protocol.startsWith('http') && !isNative()) {
    const hadController = !!navigator.serviceWorker.controller;
    navigator.serviceWorker.register('sw.js').catch(() => {});
    navigator.serviceWorker.addEventListener('controllerchange', () => {
      if (hadController) toast(lang() === 'vi' ? 'Đã có phiên bản mới – đóng và mở lại app để cập nhật' : 'A new version is available – close and reopen the app to update');
    });
  }
  sync(false);
})();
