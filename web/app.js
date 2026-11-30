'use strict';
/* =====================================================================
   PERSONAL FINANCE – offline-first PWA
   - All data lives in IndexedDB on the device → works 100% without internet.
   - Every change is flagged "_dirty" and pushed to Google Sheets when online.
   - Devices are merged by updatedAt (last write wins).
   ===================================================================== */

const TABLES = ['transactions', 'wallets', 'categories', 'budgets'];
const TYPE_LABEL = {expense: 'Expense', income: 'Income', transfer: 'Transfer'};
const EMOJIS = '🍜 ☕ 🍺 🛒 🛵 🚗 ⛽ 🏠 💡 📱 🌐 🛍️ 👕 💄 🎮 🎬 ✈️ 💊 🏋️ 📚 👪 👶 🐶 🎁 💼 📈 🏦 💰 💵 💳 🐷 🔧 ❤️ 📦'.split(' ');
const WD = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
const WD_LONG = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
const TITLES = {activity: 'Activity', insights: 'Insights', settings: 'Settings'};

/* Line icons (24×24, stroke) */
const ICON = {
  home: '<path d="M3 10.5 12 3l9 7.5V20a1 1 0 0 1-1 1h-5v-6h-6v6H4a1 1 0 0 1-1-1z"/>',
  activity: '<path d="M8 6h13M8 12h13M8 18h13"/><circle cx="3.5" cy="6" r="1"/><circle cx="3.5" cy="12" r="1"/><circle cx="3.5" cy="18" r="1"/>',
  insights: '<path d="M21 12a9 9 0 1 1-9-9v9z"/><path d="M15 3.4A9 9 0 0 1 20.6 9H15z"/>',
  settings: '<path d="M4 7h9M17 7h3M4 17h3M11 17h9"/><circle cx="15" cy="7" r="2"/><circle cx="9" cy="17" r="2"/>',
  plus: '<path d="M12 5v14M5 12h14"/>',
  arrowIn: '<path d="M17 7 7 17M7 9v8h8"/>',
  arrowOut: '<path d="M7 17 17 7M9 7h8v8"/>',
  mic: '<rect x="9" y="3" width="6" height="11" rx="3"/><path d="M5 11a7 7 0 0 0 14 0M12 18v3"/>',
  send: '<path d="M12 19V5M5 12l7-7 7 7"/>',
  spark: '<path d="M12 3l1.8 4.9L19 9.7l-5.2 1.8L12 16.4l-1.8-4.9L5 9.7l5.2-1.8zM19 15l.8 2.2L22 18l-2.2.8L19 21l-.8-2.2L16 18l2.2-.8z"/>'
};
const svg = (n, cls = 'i') => `<svg class="${cls}" viewBox="0 0 24 24" aria-hidden="true">${ICON[n]}</svg>`;
const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const CURRENCY = '₫';

/* Default data – fixed IDs so several devices seeding at once never create duplicates */
const SEED_CATS = [
  ['c_food', 'Food & Drinks', 'expense', '🍜', '#ef4444'], ['c_transport', 'Transport', 'expense', '🛵', '#f97316'],
  ['c_housing', 'Housing', 'expense', '🏠', '#a855f7'], ['c_bills', 'Bills', 'expense', '💡', '#eab308'],
  ['c_shopping', 'Shopping', 'expense', '🛍️', '#ec4899'], ['c_entertainment', 'Entertainment', 'expense', '🎮', '#8b5cf6'],
  ['c_health', 'Health', 'expense', '💊', '#14b8a6'], ['c_education', 'Education', 'expense', '📚', '#3b82f6'],
  ['c_family', 'Family', 'expense', '👪', '#f43f5e'], ['c_other_expense', 'Other expense', 'expense', '📦', '#64748b'],
  ['c_salary', 'Salary', 'income', '💼', '#16a34a'], ['c_bonus', 'Bonus', 'income', '🎁', '#22c55e'],
  ['c_business', 'Business', 'income', '📈', '#0d9488'], ['c_interest', 'Interest', 'income', '🏦', '#0284c7'],
  ['c_other_income', 'Other income', 'income', '💰', '#65a30d']
];
const SEED_WALLETS = [['w_cash', 'Cash', '💵'], ['w_bank', 'Bank', '🏦']];

let S = {
  transactions: [], wallets: [], categories: [], budgets: [], seeded: false,
  sync: {url: '', key: '', serverTs: 0, lastSync: 0, lastError: ''},
  prefs: {defaultWallet: 'w_bank'},
  inbox: [],      // transactions detected from bank messages, waiting for confirmation (this device only)
  inboxSeen: []   // ids already handled, so the same message is never offered twice
};
const APK_URL = 'https://github.com/williamdomm/personal-finance-pwa/releases/latest/download/personal-finance.apk';
const isNative = () => !!(window.Capacitor && window.Capacitor.isNativePlatform && window.Capacitor.isNativePlatform());
let curMonth = today().slice(0, 7);
let tab = 'home';
let actView = 'list';     // Activity: list | calendar
let insView = 'reports';  // Insights: reports | budgets
let repType = 'expense';
let selDay = today();
let charts = {};
let syncing = false, syncTimer = null;
const filt = {wallet: '', type: '', q: ''};

/* ================= On-device storage (IndexedDB) ================= */
const idb = {
  _db: null,
  open() {
    return this._db || (this._db = new Promise((res, rej) => {
      const r = indexedDB.open('personal-finance', 1);
      r.onupgradeneeded = () => r.result.createObjectStore('kv');
      r.onsuccess = () => res(r.result);
      r.onerror = () => rej(r.error);
    }));
  },
  async get(k) {
    const db = await this.open();
    return new Promise((res, rej) => {
      const q = db.transaction('kv').objectStore('kv').get(k);
      q.onsuccess = () => res(q.result); q.onerror = () => rej(q.error);
    });
  },
  async set(k, v) {
    const db = await this.open();
    return new Promise((res, rej) => {
      const tx = db.transaction('kv', 'readwrite');
      tx.objectStore('kv').put(v, k);
      tx.oncomplete = () => res(); tx.onerror = () => rej(tx.error);
    });
  }
};
let saveChain = Promise.resolve();
function persist() {
  const snap = JSON.parse(JSON.stringify(S));
  saveChain = saveChain.then(() => idb.set('state', snap)).catch(e => toast('Could not save data: ' + e.message, 'err'));
  return saveChain;
}

/* ================= Helpers ================= */
const $ = id => document.getElementById(id);
function esc(s) { return String(s ?? '').replace(/[&<>"']/g, c => ({'&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'}[c])); }
function fmt(n) { return new Intl.NumberFormat('en-US').format(Math.round(+n || 0)) + ' ' + CURRENCY; }
function fmtShort(n) {
  n = +n || 0; const a = Math.abs(n), s = n < 0 ? '−' : '';
  if (a >= 1e9) return s + (a / 1e9).toLocaleString('en-US', {maximumFractionDigits: 2}) + 'B';
  if (a >= 1e6) return s + (a / 1e6).toLocaleString('en-US', {maximumFractionDigits: 1}) + 'M';
  return s + fmt(a);
}
function pad(n) { return String(n).padStart(2, '0'); }
function today() { const d = new Date(); return d.getFullYear() + '-' + pad(d.getMonth() + 1) + '-' + pad(d.getDate()); }
function stamp() { const d = new Date(); return today() + ' ' + pad(d.getHours()) + ':' + pad(d.getMinutes()) + ':' + pad(d.getSeconds()); }
function timeAgo(ms) {
  if (!ms) return 'never';
  const s = (Date.now() - ms) / 1000;
  if (s < 60) return 'just now';
  if (s < 3600) return Math.floor(s / 60) + ' min ago';
  if (s < 86400) return Math.floor(s / 3600) + ' h ago';
  const d = new Date(ms); return MONTHS[d.getMonth()] + ' ' + d.getDate() + ', ' + pad(d.getHours()) + ':' + pad(d.getMinutes());
}
function newId(p) { return p + Date.now().toString(36) + Math.random().toString(36).slice(2, 7); }
function ym(d) { return String(d).slice(0, 7); }
function fmtDate(s) { return MONTHS[Number(s.slice(5, 7)) - 1] + ' ' + Number(s.slice(8, 10)); }
function fmtDayLong(s) {
  if (s === today()) return 'Today, ' + fmtDate(s);
  return WD[new Date(s + 'T00:00:00').getDay()] + ', ' + fmtDate(s);
}
function monthName(m) { return MONTHS[Number(m.slice(5)) - 1] + ' ' + m.slice(0, 4); }
function shiftMonth(m, d) {
  let [y, mo] = m.split('-').map(Number); mo += d;
  while (mo < 1) { mo += 12; y--; } while (mo > 12) { mo -= 12; y++; }
  return y + '-' + pad(mo);
}
function safeColor(c) { return /^#[0-9a-fA-F]{6}$/.test(c) ? c : '#94a3b8'; }
function parseMoney(v) { v = String(v || ''); const neg = v.trim().startsWith('-'); const d = v.replace(/\D/g, ''); return (neg ? -1 : 1) * Number(d || 0); }
function moneyStr(n) { return n ? Number(n).toLocaleString('en-US') : ''; }
function bindMoney(el) {
  el.addEventListener('input', () => {
    const neg = el.dataset.neg && el.value.trim().startsWith('-');
    const d = el.value.replace(/\D/g, '');
    el.value = (neg ? '-' : '') + (d ? Number(d).toLocaleString('en-US') : '');
  });
}
let toastTimer;
function toast(msg, type) {
  const t = $('toast'); t.textContent = msg; t.className = 'show' + (type === 'err' ? ' err' : '');
  clearTimeout(toastTimer); toastTimer = setTimeout(() => t.className = '', 2600);
}

/* ================= Data access ================= */
const live = t => S[t].filter(r => !r.deleted);
const byId = (t, id) => S[t].find(r => r.id === id);
function catOf(id) { return byId('categories', id) || {name: '(Unknown)', icon: '❔', color: '#94a3b8'}; }
function catColor(id) { return safeColor(catOf(id).color); }
function walletName(id) { const w = byId('wallets', id); return w ? w.name : '(Unknown)'; }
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
function commit(msg) {
  closeModal();
  if (msg) toast(msg);
  persist(); render(); setSyncUI(); scheduleSync();
}

function ensureSeed() {
  if (S.seeded) return;
  const base = {updatedAt: 1, deleted: 0, _dirty: 1};
  SEED_CATS.forEach(([id, name, type, icon, color]) => { if (!byId('categories', id)) S.categories.push({id, name, type, icon, color, ...base}); });
  SEED_WALLETS.forEach(([id, name, icon]) => { if (!byId('wallets', id)) S.wallets.push({id, name, initial: 0, icon, ...base}); });
  S.seeded = true;
}

/* ================= Sync with Google Sheets ================= */
function pendingCount() { return TABLES.reduce((n, t) => n + S[t].filter(r => r._dirty).length, 0); }
function syncReady() { return !!(S.sync.url && S.sync.key); }

function setSyncUI() {
  const b = $('syncBtn'); const n = pendingCount(); let txt, cls = '';
  if (!syncReady()) txt = 'Local only';
  else if (syncing) { txt = 'Syncing…'; cls = 'busy'; }
  else if (!navigator.onLine) { txt = n ? `Offline · ${n}` : 'Offline'; cls = n ? 'warn' : ''; }
  else if (S.sync.lastError) { txt = 'Sync error'; cls = 'err'; }
  else if (n) { txt = `${n} pending`; cls = 'warn'; }
  else { txt = 'Synced'; cls = 'ok'; }
  b.innerHTML = `<i class="dot"></i>${txt}`; b.className = 'sync ' + cls;
  const info = $('syncInfo'); if (info) info.innerHTML = syncInfoHtml();
}
function syncInfoHtml() {
  const n = pendingCount();
  if (!syncReady()) return 'Not connected. Data is stored on this device only.';
  return `Last sync: <b>${timeAgo(S.sync.lastSync)}</b> · Pending changes: <b>${n}</b>` +
    (S.sync.lastError ? `<div class="alert">${esc(S.sync.lastError)}</div>` : '');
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
    try { data = JSON.parse(text); }
    catch (e) { throw new Error('The server did not return valid data. Check the URL and that "Who has access" is set to "Anyone".'); }
    if (!data.ok) throw new Error(data.error || 'Unknown error');
    return data;
  } catch (e) {
    if (e.name === 'AbortError') throw new Error('The server timed out');
    if (e instanceof TypeError) throw new Error('Could not reach the server');
    throw e;
  } finally { clearTimeout(to); }
}

async function sync(manual) {
  if (!syncReady()) { if (manual) toast('Sync is not set up (Settings → Sync)', 'err'); return; }
  if (!navigator.onLine) { if (manual) toast('You are offline – will sync automatically when online', 'err'); setSyncUI(); return; }
  if (syncing) return;
  syncing = true; setSyncUI();
  try {
    const changes = {}, sent = {};
    TABLES.forEach(t => {
      changes[t] = S[t].filter(r => r._dirty).map(r => { const o = {...r}; delete o._dirty; return o; });
      sent[t] = new Map(changes[t].map(r => [r.id, r.updatedAt]));
    });
    const data = await api({key: S.sync.key, action: 'sync', since: S.sync.serverTs, changes});
    // Clear the flag on records that were sent (unless they were edited again while sending)
    TABLES.forEach(t => S[t].forEach(r => { if (r._dirty && sent[t].get(r.id) === r.updatedAt) delete r._dirty; }));
    // Merge changes from the server: the newer version wins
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
    if (manual) toast(received ? `Synced (${received} new changes)` : 'Synced');
  } catch (e) {
    S.sync.lastError = e.message;
    persist();
    if (manual) toast('Sync error: ' + e.message, 'err');
  } finally {
    syncing = false; setSyncUI();
    if (pendingCount() && !S.sync.lastError) scheduleSync(1500); // changes were made while syncing
  }
}

/* ================= Rendering ================= */
function go(t) { tab = t; render(); window.scrollTo(0, 0); }
function render() {
  document.querySelectorAll('nav.tabs button[data-tab]').forEach(b => b.classList.toggle('on', b.dataset.tab === tab));
  const h = new Date().getHours();
  $('hdTitle').textContent = tab === 'home' ? (h < 12 ? 'Good morning' : h < 18 ? 'Good afternoon' : 'Good evening') : TITLES[tab];
  $('hdSub').textContent = tab === 'home' ? WD_LONG[new Date().getDay()] + ', ' + fmtDate(today()) : '';
  $('monthBar').classList.toggle('hidden', tab === 'settings');
  $('monthLabel').textContent = monthName(curMonth);
  Object.values(charts).forEach(c => c.destroy()); charts = {};
  ({home: renderHome, activity: renderActivity, insights: renderInsights, settings: renderSettings})[tab]($('view'));
}

function txItem(t, showDate = true) {
  let icon, color, name, sign, cls, where;
  if (t.type === 'transfer') {
    icon = '🔁'; color = '#3b82f6'; name = 'Transfer'; cls = 'tr'; sign = '';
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
    const sp = spent(b.categoryId, curMonth), pct = b.limit > 0 ? sp / b.limit * 100 : 0, n = esc(catOf(b.categoryId).name);
    if (pct >= 100) return `<div class="alert">⚠️ <span><b>${n}</b> is over budget by ${fmtShort(sp - b.limit)} (${pct.toFixed(0)}%)</span></div>`;
    if (pct >= 80) return `<div class="alert warn">🔔 <span><b>${n}</b> has used ${pct.toFixed(0)}% of its budget</span></div>`;
    return '';
  }).join('');
}

const emptyState = (ill, text) => `<div class="empty"><span class="ill">${ill}</span>${text}</div>`;

/* ================= Tab: Home ================= */
function renderHome(v) {
  const wallets = live('wallets');
  const total = wallets.reduce((s, w) => s + walletBalance(w.id), 0);
  const {inc, exp} = sums(monthTx());
  const prev = sums(monthTx(shiftMonth(curMonth, -1)));
  const pctChange = (a, b) => b ? Math.round((a - b) / b * 100) : null;
  const delta = d => d === null ? '<div class="delta">No data last month</div>'
    : `<div class="delta ${d > 0 ? 'up' : d < 0 ? 'down' : ''}">${d > 0 ? '▲' : d < 0 ? '▼' : '='} ${Math.abs(d)}% vs last month</div>`;

  const by = {};
  monthTx().filter(t => t.type === 'expense').forEach(t => by[t.categoryId] = (by[t.categoryId] || 0) + +t.amount);
  const top = Object.entries(by).sort((a, b) => b[1] - a[1]).slice(0, 4);
  const max = top.length ? top[0][1] : 1;
  const recent = sortTx(live('transactions')).slice(0, 5);
  const alerts = budgetAlerts();

  const nIn = S.inbox.length;
  v.innerHTML = `
  <form class="quick" id="quickForm" autocomplete="off">
    <span class="q-ico">${svg('spark')}</span>
    <input id="quickIn" placeholder="phở 45k, grab 30k hôm qua…" enterkeyhint="send" aria-label="Quick add">
    ${SR && !isNative() ? `<button type="button" class="q-btn" id="micBtn" aria-label="Voice input">${svg('mic')}</button>` : ''}
    <button type="submit" class="q-btn send" aria-label="Add">${svg('send')}</button>
  </form>
  ${nIn ? `<button class="inbox-banner" data-inbox="1"><span class="ib-ico">📥</span><span><b>${nIn} new transaction${nIn > 1 ? 's' : ''}</b><br><small>detected from your bank</small></span><span class="go">Review ›</span></button>` : ''}
  <div class="hero">
    <div class="lbl">Total balance</div>
    <div class="amt-xl">${fmt(total)}</div>
    <div class="chips">${wallets.map(w => { const b = walletBalance(w.id);
      return `<div class="chip" data-wallet="${esc(w.id)}"><div>${esc(w.icon)} ${esc(w.name)}</div><b class="${b < 0 ? 'exp' : ''}">${fmt(b)}</b></div>`; }).join('')}</div>
  </div>
  <div class="tiles">
    <div class="tile in"><div class="tico">${svg('arrowIn')}</div><div class="muted">Income</div><div class="v">${fmtShort(inc)}</div>${delta(pctChange(inc, prev.inc))}</div>
    <div class="tile out"><div class="tico">${svg('arrowOut')}</div><div class="muted">Expenses</div><div class="v">${fmtShort(exp)}</div>${delta(pctChange(exp, prev.exp))}</div>
  </div>
  ${alerts ? `<div class="card" style="padding:4px 12px 12px">${alerts}</div>` : ''}
  ${top.length ? `<div class="sec"><h3>Top spending</h3><button class="link" data-goto="insights:reports">See report</button></div>
  <div class="card spend">${top.map(([id, a]) => { const c = catOf(id);
    return `<div><div class="row"><span>${esc(c.icon)} ${esc(c.name)}</span><b>${fmt(a)}</b></div>${progress(a, max, catColor(id))}</div>`; }).join('<div style="height:8px"></div>')}</div>` : ''}
  <div class="sec"><h3>Recent</h3><button class="link" data-goto="activity:list">See all</button></div>
  <div class="card" style="padding:4px 16px">${recent.length ? recent.map(t => txItem(t)).join('') : emptyState('🧾', 'No transactions yet.<br>Type above or tap + to add one.')}</div>`;
  bindQuick();
}

function bindQuick() {
  const f = $('quickForm'); if (!f) return;
  f.onsubmit = e => { e.preventDefault(); processQuick($('quickIn').value); };
  if ($('micBtn')) $('micBtn').onclick = startVoice;
}

/* ================= Tab: Activity (list + calendar) ================= */
function segHtml(id, items, cur, attr) {
  return `<div class="seg top" id="${id}">${items.map(([k, l]) => `<button data-${attr}="${k}" class="${cur === k ? 'on' : ''}">${l}</button>`).join('')}</div>`;
}
function renderActivity(v) {
  v.innerHTML = segHtml('actSeg', [['list', 'List'], ['calendar', 'Calendar']], actView, 'act') + '<div id="actBody"></div>';
  $('actSeg').onclick = e => { const b = e.target.closest('[data-act]'); if (b) { actView = b.dataset.act; renderActivity(v); } };
  if (actView === 'list') renderTx($('actBody')); else renderCal($('actBody'));
}

/* ================= Tab: Insights (reports + budgets) ================= */
function renderInsights(v) {
  v.innerHTML = segHtml('insSeg', [['reports', 'Reports'], ['budgets', 'Budgets']], insView, 'ins') + '<div id="insBody"></div>';
  $('insSeg').onclick = e => { const b = e.target.closest('[data-ins]'); if (b) { insView = b.dataset.ins; render(); } };
  if (insView === 'reports') renderReport($('insBody')); else renderBudget($('insBody'));
}

/* ================= Tab: Calendar ================= */
function fmtCompact(n) {
  const a = Math.abs(+n || 0);
  if (a >= 1e9) return (a / 1e9).toLocaleString('en-US', {maximumFractionDigits: 1}) + 'B';
  if (a >= 1e6) return (a / 1e6).toLocaleString('en-US', {maximumFractionDigits: a >= 1e7 ? 0 : 1}) + 'M';
  if (a >= 1e3) return Math.round(a / 1e3) + 'k';
  return String(Math.round(a));
}
function renderCal(v, keepScroll) {
  const [y, m] = curMonth.split('-').map(Number);
  if (ym(selDay) !== curMonth) selDay = ym(today()) === curMonth ? today() : curMonth + '-01';
  const list = monthTx();
  const byDay = {};
  list.forEach(t => {
    const o = byDay[t.date] = byDay[t.date] || {inc: 0, exp: 0, n: 0, tr: 0};
    o.n++;
    if (t.type === 'income') o.inc += +t.amount; else if (t.type === 'expense') o.exp += +t.amount; else o.tr++;
  });
  const {inc, exp} = sums(list);
  const daysIn = new Date(y, m, 0).getDate();
  const lead = (new Date(y, m - 1, 1).getDay() + 6) % 7; // weeks start on Monday
  const isCur = ym(today()) === curMonth;
  const daysPassed = isCur ? Number(today().slice(8)) : daysIn;
  const spendDays = Object.values(byDay).filter(o => o.exp > 0).length;

  let cells = '';
  for (let i = 0; i < lead; i++) cells += '<div class="d blank"></div>';
  for (let dd = 1; dd <= daysIn; dd++) {
    const ds = curMonth + '-' + pad(dd), o = byDay[ds];
    const col = (lead + dd - 1) % 7;
    const cls = ['d', col === 6 ? 'sun' : '', ds === today() ? 'today' : '', ds === selDay ? 'sel' : ''].join(' ');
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
      <div><div class="muted">Income</div><b class="inc">${fmtShort(inc)}</b></div>
      <div><div class="muted">Expenses</div><b class="exp">${fmtShort(exp)}</b></div>
      <div><div class="muted">Net</div><b class="${inc - exp < 0 ? 'exp' : 'inc'}">${fmtShort(inc - exp)}</b></div>
    </div>
    <div class="muted" style="text-align:center;margin-top:8px">Avg. spending ${fmtShort(avg)}/day · ${spendDays} days with expenses</div>
  </div>
  <div class="card" style="padding:10px 8px">
    <div class="cal">${['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'].map((w, i) => `<div class="wd ${i === 6 ? 'sun' : ''}">${w}</div>`).join('')}${cells}</div>
  </div>
  <div class="card" id="dayDetail">
    <div class="row" style="margin-bottom:4px">
      <h3 style="margin:0">${fmtDayLong(selDay)}, ${selDay.slice(0, 4)}</h3>
      <button class="btn sm" id="addOnDay">+ Add</button>
    </div>
    ${dayList.length ? `<div class="muted">${dayList.length} transaction${dayList.length > 1 ? 's' : ''} · <span class="inc">In ${fmt(ds.inc)}</span> · <span class="exp">Out ${fmt(ds.exp)}</span></div>
      ${dayList.map(t => txItem(t, false)).join('')}`
      : '<div class="empty" style="padding:16px 0">No transactions on this day</div>'}
  </div>`;
  $('addOnDay').onclick = () => openTxForm(null, selDay);
  if (keepScroll) {
    const r = $('dayDetail').getBoundingClientRect();
    if (r.top > window.innerHeight - 160) $('dayDetail').scrollIntoView({behavior: 'smooth', block: 'start'});
  }
}

/* Month picker (tap the month label in the header) */
function openMonthPicker() {
  let year = Number(curMonth.slice(0, 4));
  const draw = () => {
    const expBy = {};
    live('transactions').forEach(t => { if (t.type === 'expense' && t.date.startsWith(year + '-')) expBy[ym(t.date)] = (expBy[ym(t.date)] || 0) + +t.amount; });
    $('mgrid').innerHTML = MONTHS.map((name, i) => {
      const key = year + '-' + pad(i + 1);
      return `<button type="button" data-m="${key}" class="${key === curMonth ? 'on' : ''} ${key === ym(today()) ? 'now' : ''}">${name}<small>${expBy[key] ? '−' + fmtCompact(expBy[key]) : ''}</small></button>`;
    }).join('');
    $('pyear').textContent = year;
  };
  openModal(`<h3>Choose a month</h3>
    <div class="yearbar"><button type="button" id="py-">‹</button><b id="pyear"></b><button type="button" id="py+">›</button></div>
    <div class="mgrid" id="mgrid"></div>
    <div class="hint" style="text-align:center">Red figures: total expenses for the month</div>
    <div class="actions"><button class="btn" id="mCancel">Close</button><button class="btn pri" id="pNow">This month</button></div>`);
  draw();
  $('py-').onclick = () => { year--; draw(); };
  $('py+').onclick = () => { year++; draw(); };
  $('mgrid').onclick = e => { const b = e.target.closest('[data-m]'); if (b) { curMonth = b.dataset.m; closeModal(); render(); } };
  $('pNow').onclick = () => { curMonth = ym(today()); selDay = today(); closeModal(); render(); };
  $('mCancel').onclick = closeModal;
}

/* ================= Tab: Transactions ================= */
function renderTx(v) {
  v.innerHTML = `
  <div class="card">
    <div class="filters">
      <select id="fw"><option value="">All wallets</option>${live('wallets').map(w => `<option value="${esc(w.id)}" ${filt.wallet === w.id ? 'selected' : ''}>${esc(w.name)}</option>`).join('')}</select>
      <select id="ft">${[['', 'All types'], ['expense', 'Expenses'], ['income', 'Income'], ['transfer', 'Transfers']].map(([k, l]) => `<option value="${k}" ${filt.type === k ? 'selected' : ''}>${l}</option>`).join('')}</select>
      <input id="fq" type="search" placeholder="🔍 Search notes, categories…" value="${esc(filt.q)}">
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
  const q = filt.q.trim().toLowerCase();
  const list = sortTx(monthTx().filter(t =>
    (!filt.wallet || t.walletId === filt.wallet || t.toWalletId === filt.wallet) &&
    (!filt.type || t.type === filt.type) &&
    (!q || [t.note, catOf(t.categoryId).name, walletName(t.walletId), t.toWalletId ? walletName(t.toWalletId) : ''].join(' ').toLowerCase().includes(q))));
  const {inc, exp} = sums(list);
  $('txSum').innerHTML = `${list.length} transaction${list.length === 1 ? '' : 's'} · <span class="inc">+${fmt(inc)}</span> · <span class="exp">−${fmt(exp)}</span>`;
  if (!list.length) { $('txList').innerHTML = '<div class="card empty">No transactions this month</div>'; return; }
  const groups = {};
  list.forEach(t => (groups[t.date] = groups[t.date] || []).push(t));
  $('txList').innerHTML = Object.keys(groups).map(d => {
    const g = groups[d], s = sums(g);
    return `<div class="day"><span>${fmtDayLong(d)}</span><span>${s.inc ? '<span class="inc">+' + fmt(s.inc) + '</span> ' : ''}${s.exp ? '<span class="exp">−' + fmt(s.exp) + '</span>' : ''}</span></div>
      <div class="card" style="padding:2px 14px">${g.map(t => txItem(t, false)).join('')}</div>`;
  }).join('');
}

/* ================= Tab: Reports ================= */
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
    <div class="seg">${['expense', 'income'].map(k => `<button class="${repType === k ? 'on' : ''}" data-rep="${k}">${k === 'expense' ? 'Expenses' : 'Income'}</button>`).join('')}</div>
    <div style="text-align:center;margin:14px 0 6px"><div class="muted">Total ${isExp ? 'expenses' : 'income'} this month</div><div class="big ${isExp ? 'exp' : 'inc'}">${fmt(total)}</div></div>
    ${rows.length ? `<div style="position:relative;height:220px"><canvas id="pie"></canvas></div>
      <div class="legend" style="margin-top:10px">${rows.map(([id, a]) => `<div class="row">
        <span><span class="dot" style="background:${catColor(id)}"></span>${esc(catOf(id).icon)} ${esc(catOf(id).name)}</span>
        <span>${fmt(a)} <span class="muted">${(a / total * 100).toFixed(1)}%</span></span></div>`).join('')}</div>`
      : '<div class="empty">No data for this month</div>'}
  </div>
  <div class="card">
    <h3>Income vs. expenses – last 6 months</h3>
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
    data: {labels: months.map(m => MONTHS[Number(m.slice(5)) - 1]),
      datasets: [{label: 'Income', data: ms.map(s => s.inc), backgroundColor: cv('--inc'), borderRadius: 8, borderSkipped: false, maxBarThickness: 18},
                 {label: 'Expenses', data: ms.map(s => s.exp), backgroundColor: cv('--exp'), borderRadius: 8, borderSkipped: false, maxBarThickness: 18}]},
    options: {maintainAspectRatio: false, scales: {x: {grid: {display: false}, border: {display: false}}, y: {grid: {color: cv('--line')}, border: {display: false}, ticks: {callback: x => fmtShort(x)}}},
      plugins: {legend: {labels: {usePointStyle: true, pointStyle: 'rectRounded'}}, tooltip: {callbacks: {label: c => ' ' + c.dataset.label + ': ' + fmt(c.raw)}}}}
  });
}

/* ================= Tab: Budgets ================= */
function renderBudget(v) {
  const items = live('budgets').map(b => { const sp = spent(b.categoryId, curMonth); return {b, sp, pct: b.limit > 0 ? sp / b.limit * 100 : 0}; })
    .sort((a, b) => b.pct - a.pct);
  const tl = items.reduce((s, i) => s + +i.b.limit, 0), ts = items.reduce((s, i) => s + i.sp, 0);
  v.innerHTML = `
  ${items.length ? `<div class="card">
    <div class="muted">Spent / total budget</div>
    <div class="big">${fmtShort(ts)} <span class="muted" style="font-size:16px">/ ${fmtShort(tl)}</span></div>
    ${progress(ts, tl)}
    <div class="muted" style="margin-top:6px">${tl - ts >= 0 ? fmt(tl - ts) + ' left' : '<span class="exp">Over by ' + fmt(ts - tl) + '</span>'}</div>
  </div>` : ''}
  <div class="card">
    ${items.length ? items.map(({b, sp, pct}) => { const c = catOf(b.categoryId);
      return `<div class="tx" data-budget="${esc(b.id)}">
        <div class="ico" style="background:${safeColor(c.color)}22">${esc(c.icon)}</div>
        <div class="mid">
          <div class="row"><span class="name">${esc(c.name)}</span><span class="muted">${pct.toFixed(0)}%</span></div>
          ${progress(sp, b.limit)}
          <div class="row muted" style="margin-top:4px"><span>${fmtShort(sp)} / ${fmtShort(b.limit)}</span>
            <span class="${sp > b.limit ? 'exp' : ''}">${sp <= b.limit ? fmtShort(b.limit - sp) + ' left' : 'Over ' + fmtShort(sp - b.limit)}</span></div>
        </div></div>`; }).join('')
      : '<div class="empty">No budgets yet.<br>Set a monthly spending limit for each category.</div>'}
    <button class="btn pri block" style="margin-top:10px" id="addBudget">+ Add budget</button>
  </div>`;
  $('addBudget').onclick = () => openBudgetForm(null);
}

/* ================= Tab: Settings ================= */
function renderSettings(v) {
  v.innerHTML = `
  <div class="card">
    <h3>☁️ Google Sheets sync</h3>
    <div class="muted" id="syncInfo">${syncInfoHtml()}</div>
    <label class="f">Web App URL (Apps Script)</label>
    <input id="sUrl" placeholder="https://script.google.com/macros/s/…/exec" value="${esc(S.sync.url)}" autocomplete="off">
    <label class="f">Sync key</label>
    <input id="sKey" placeholder="Shown when you run the setup function" value="${esc(S.sync.key)}" autocomplete="off">
    <div class="hint">The app always works offline. When online, changes are pushed to your Sheet automatically. On a new device, enter the same URL + key to download all your data.</div>
    <div class="actions">
      <button class="btn" id="sSave">Save &amp; connect</button>
      <button class="btn pri" id="sNow">🔄 Sync now</button>
    </div>
  </div>
  <div class="card">
    <h3>⚙️ Preferences</h3>
    <label class="f" style="margin-top:0">Default wallet</label>
    <select id="defWallet">${live('wallets').map(w => `<option value="${esc(w.id)}" ${w.id === defaultWalletId() ? 'selected' : ''}>${esc(w.icon)} ${esc(w.name)}</option>`).join('')}</select>
    <div class="hint">Pre-selected when you add a transaction or a bank message is detected.</div>
  </div>
  <div class="card">
    <h3>✨ AI quick add</h3>
    <label class="switch-row"><span>Use AI for complex sentences</span><input type="checkbox" id="aiOn" ${S.prefs.ai !== false ? 'checked' : ''}></label>
    <div class="ai-row"><span><b>On-device</b> · Gemini Nano</span><span id="aiNano" class="muted">…</span></div>
    <div class="ai-row"><span><b>Online</b> · Gemini</span><span id="aiCloud" class="muted">…</span></div>
    <button class="btn block hidden" id="nanoDl" style="margin-top:8px">Download on-device model</button>
    <div class="hint">Short notes like “phở 45k tiền mặt” are understood offline, without AI. Longer sentences use Gemini Nano on your phone (offline, private) or, when online, Gemini through your own Apps Script. Only the sentence and your category / wallet names are sent.</div>
  </div>
  <div class="card">
    <h3>🏦 Bank notifications</h3>
    ${isNative() ? `<div class="muted" id="notifState">Checking…</div>
      <div class="hint">The app reads balance-change notifications from your bank and e-wallet apps (even when it's closed) and puts them in the Bank inbox for you to confirm. Nothing leaves your phone.<br>Switch greyed out? Android 13+: Settings → Apps → Finance → ⋮ → <b>Allow restricted settings</b>.</div>
      <div class="actions"><button class="btn" id="openInbox">📥 Inbox (${S.inbox.length})</button><button class="btn pri" id="notifBtn">Enable access</button></div>`
    : `<div class="hint" style="margin-top:0">Install the <b>Android app</b> to capture bank notifications automatically. On any device you can also <b>share</b> or <b>paste</b> a bank SMS into the Bank inbox.</div>
      <div class="actions"><a class="btn" href="${APK_URL}" target="_blank" rel="noopener" style="text-decoration:none;text-align:center">⬇️ Android app</a><button class="btn pri" id="openInbox">📥 Inbox (${S.inbox.length})</button></div>`}
  </div>
  <div class="card">
    <div class="row" style="margin-bottom:4px"><h3 style="margin:0">Wallets / Accounts</h3><button class="btn sm" id="addWallet">+ Add wallet</button></div>
    ${live('wallets').map(w => { const b = walletBalance(w.id);
      return `<div class="tx" data-wallet="${esc(w.id)}"><div class="ico" style="background:var(--bg)">${esc(w.icon)}</div>
        <div class="mid"><div class="name">${esc(w.name)}</div><div class="sub">Opening balance: ${fmt(w.initial)}</div></div>
        <div class="amt ${b < 0 ? 'exp' : ''}">${fmt(b)}</div></div>`; }).join('') || '<div class="empty">No wallets yet</div>'}
  </div>
  ${['expense', 'income'].map(tp => `<div class="card">
    <div class="row"><h3 style="margin:0">${tp === 'expense' ? 'Expense' : 'Income'} categories</h3><button class="btn sm" data-addcat="${tp}">+ Add</button></div>
    <div class="catgrid" style="margin-top:10px">${live('categories').filter(c => c.type === tp).map(c =>
      `<button data-cat="${esc(c.id)}"><span>${esc(c.icon)}</span>${esc(c.name)}</button>`).join('')}</div>
  </div>`).join('')}
  <div class="card">
    <h3>💾 Manual backup</h3>
    <div class="hint" style="margin:0 0 10px">Export a backup file to keep it safe, or to move to a new device without internet.</div>
    <div class="actions" style="margin-top:0">
      <button class="btn ${isNative() ? 'hidden' : ''}" id="exportBtn">⬇️ Export</button>
      <button class="btn" id="importBtn">⬆️ Import</button>
    </div>
  </div>`;

  $('sSave').onclick = saveSyncSettings;
  $('defWallet').onchange = e => { S.prefs.defaultWallet = e.target.value; persist(); toast('Default wallet saved'); };
  $('aiOn').onchange = e => { S.prefs.ai = e.target.checked; persist(); };
  refreshAiStatus();
  $('openInbox').onclick = openInbox;
  if (isNative()) {
    notifStatus().then(on => {
      if (!$('notifState')) return;
      $('notifState').innerHTML = on ? '<b class="inc">● Enabled</b> – bank notifications are captured' : '<b class="exp">● Not enabled</b> – tap “Enable access” and turn on <b>Finance</b>';
      $('notifBtn').textContent = on ? 'Settings' : 'Enable access';
    });
    $('notifBtn').onclick = () => BankN && BankN.openSettings();
  }
  $('sNow').onclick = () => sync(true);
  $('addWallet').onclick = () => openWalletForm(null);
  document.querySelectorAll('[data-addcat]').forEach(b => b.onclick = () => openCatForm(null, b.dataset.addcat));
  $('exportBtn').onclick = exportData;
  $('importBtn').onclick = () => $('importFile').click();
}

async function saveSyncSettings() {
  const url = $('sUrl').value.trim(), key = $('sKey').value.trim();
  if (!url && !key) { // disconnect
    S.sync = {url: '', key: '', serverTs: 0, lastSync: 0, lastError: ''};
    await persist(); setSyncUI(); toast('Sync disconnected – your data is still on this device'); return;
  }
  if (!/^https:\/\/script\.google(usercontent)?\.com\//.test(url)) return toast('The URL must start with https://script.google.com/', 'err');
  if (!key) return toast('Enter your sync key', 'err');
  if (!navigator.onLine) return toast('You need to be online to connect the first time', 'err');
  $('loading').classList.remove('hidden');
  try {
    await api({key, action: 'ping'}, url);
    if (url !== S.sync.url) { // new Sheet → upload everything stored on this device
      S.sync.serverTs = 0;
      TABLES.forEach(t => S[t].forEach(r => r._dirty = 1));
    }
    S.sync.url = url; S.sync.key = key; S.sync.lastError = '';
    await persist();
    toast('Connected');
    await sync(true);
    render();
  } catch (e) {
    toast(e.message, 'err');
  } finally {
    $('loading').classList.add('hidden');
  }
}

function exportData() {
  const data = {app: 'personal-finance', version: 1, exportedAt: new Date().toISOString()};
  TABLES.forEach(t => data[t] = S[t].map(r => { const o = {...r}; delete o._dirty; return o; }));
  const blob = new Blob([JSON.stringify(data)], {type: 'application/json'});
  const a = document.createElement('a');
  a.href = URL.createObjectURL(blob);
  a.download = 'personal-finance-backup-' + today() + '.json';
  document.body.appendChild(a); a.click(); a.remove();
  setTimeout(() => URL.revokeObjectURL(a.href), 5000);
}

$('importFile').onchange = async e => {
  const f = e.target.files[0]; e.target.value = '';
  if (!f) return;
  try {
    const data = JSON.parse(await f.text());
    if (data.app !== 'personal-finance') throw new Error('This is not a backup file from this app');
    let n = 0;
    TABLES.forEach(t => (data[t] || []).forEach(inc => {
      if (!inc || !inc.id) return;
      const i = S[t].findIndex(r => r.id === inc.id);
      if (i >= 0 && +S[t][i].updatedAt >= +inc.updatedAt) return;
      inc._dirty = 1;
      if (i >= 0) S[t][i] = inc; else S[t].push(inc);
      n++;
    }));
    commit(`Imported ${n} records`);
  } catch (err) { toast('Import failed: ' + err.message, 'err'); }
};

/* ================= Bank inbox ================= */
function hashStr(str) { let h = 0; for (const c of str) h = (h * 31 + c.codePointAt(0)) | 0; return 'x' + (h >>> 0).toString(36); }

/** The category you chose last time for the same merchant / description. */
function learnedCat(note, type) {
  const key = BankParser.merchantKey(note);
  const hit = key && sortTx(live('transactions')).find(t => t.type === type && t.categoryId && BankParser.merchantKey(t.note) === key);
  return hit ? hit.categoryId : null;
}
/** Category for a bank description: what you chose before for the same merchant, else keywords. */
function guessCat(note, type) {
  const id = learnedCat(note, type) || BankParser.guessCategory(note, type) || (type === 'income' ? 'c_other_income' : 'c_other_expense');
  const c = byId('categories', id);
  return c && !c.deleted ? id : ((live('categories').find(x => x.type === type) || {}).id || '');
}

/** E-wallet apps go to a wallet with a matching name; everything else to the default (bank) wallet. */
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

/** src: {id?, title?, text, time?, pkg?, source} → adds a draft to the inbox. Returns true if added. */
function addToInbox(src) {
  const full = [src.title, src.text].filter(Boolean).join('\n');
  const p = BankParser.parse(full, {time: src.time});
  if (!p) return false;
  const id = src.id || hashStr(full + '|' + (src.time || ''));
  if (S.inbox.some(i => i.id === id) || S.inboxSeen.includes(id)) return false;
  // The same movement can arrive twice (SMS + app notification) → keep one
  if (S.inbox.some(i => i.amount === p.amount && i.type === p.type && i.date === p.date && Math.abs((i.time || 0) - (src.time || Date.now())) < 10 * 60 * 1000)) return false;
  S.inbox.unshift({id, ...p, categoryId: guessCat(p.note, p.type), walletId: walletForSource(src),
    source: src.source || 'paste', time: src.time || Date.now(), raw: full.slice(0, 600)});
  return true;
}
function removeInbox(id) {
  S.inbox = S.inbox.filter(i => i.id !== id);
  S.inboxSeen.push(id); if (S.inboxSeen.length > 800) S.inboxSeen.splice(0, S.inboxSeen.length - 800);
}
function inboxConfirm(id) {
  const it = S.inbox.find(i => i.id === id); if (!it) return;
  upsert('transactions', {type: it.type, amount: it.amount, categoryId: it.categoryId, walletId: it.walletId, toWalletId: '',
    date: it.date, note: it.note, createdAt: stamp()}, 't');
  removeInbox(id);
}

function openInbox() {
  const draw = () => {
    $('ibList').innerHTML = S.inbox.length ? S.inbox.map(it => { const c = catOf(it.categoryId);
      return `<div class="ib" data-ib="${esc(it.id)}">
        <div class="tx" style="cursor:default"><div class="ico" style="background:${safeColor(c.color)}1f">${esc(c.icon)}</div>
          <div class="mid"><div class="name">${esc(it.note || c.name)}</div><div class="sub">${esc(c.name)} · ${esc(walletName(it.walletId))} · ${fmtDate(it.date)}</div></div>
          <div class="amt ${it.type === 'income' ? 'inc' : ''}">${it.type === 'income' ? '+' : '−'}${fmt(it.amount)}</div></div>
        <div class="ib-act"><button class="btn sm" data-ibx="skip">Skip</button><button class="btn sm" data-ibx="edit">Edit</button><button class="btn sm pri" data-ibx="add">Add</button></div>
      </div>`; }).join('') : emptyState('📭', 'All caught up!<br>New bank transactions will appear here.');
    $('ibAll').classList.toggle('hidden', S.inbox.length < 2);
  };
  openModal(`<h3>📥 Bank inbox</h3>
    <div class="hint" style="margin:-8px 0 12px">Transactions detected from your bank. Check the category, then tap Add.</div>
    <button class="btn pri block hidden" id="ibAll" style="margin-bottom:8px">Add all</button>
    <div id="ibList"></div>
    <label class="f">Paste a bank message</label>
    <textarea id="ibPaste" rows="3" placeholder="e.g. TK 1903… PS:-85,000VND SD:4,512,300VND ND: HIGHLANDS COFFEE"></textarea>
    <div class="actions"><button class="btn" id="mCancel">Close</button><button class="btn pri" id="ibParse">Read message</button></div>`);
  draw();
  $('mCancel').onclick = closeModal;
  $('ibAll').onclick = () => { const n = S.inbox.length; S.inbox.slice().forEach(i => inboxConfirm(i.id)); commit(`${n} transactions added`); };
  $('ibParse').onclick = () => {
    const v = $('ibPaste').value.trim(); if (!v) return;
    if (addToInbox({text: v, source: 'paste'})) { $('ibPaste').value = ''; persist(); draw(); render(); }
    else toast('No transaction found in this message', 'err');
  };
  $('ibList').onclick = e => {
    const b = e.target.closest('[data-ibx]'); if (!b) return;
    const id = b.closest('[data-ib]').dataset.ib, it = S.inbox.find(i => i.id === id); if (!it) return;
    if (b.dataset.ibx === 'skip') { removeInbox(id); persist(); draw(); render(); }
    else if (b.dataset.ibx === 'add') { inboxConfirm(id); persist(); draw(); render(); setSyncUI(); scheduleSync(); toast('Transaction added'); }
    else openTxForm(null, null, it);
  };
}

/* Android app: read bank notifications captured by the native listener */
let BankN = null;
function initNative() {
  if (!isNative()) return;
  LocalAI = window.Capacitor.registerPlugin('LocalAI');
  BankN = window.Capacitor.registerPlugin('BankNotifications');
  BankN.addListener('notification', () => pullNative());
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
    if (n) { persist(); if ($('modal').classList.contains('hidden')) render(); toast(`📥 ${n} new transaction${n > 1 ? 's' : ''} from your bank`); }
  } catch (e) { /* plugin not available */ }
}
async function refreshAiStatus() {
  const nano = $('aiNano'), cloud = $('aiCloud'), dl = $('nanoDl');
  if (!nano) return;
  if (!LocalAI) nano.textContent = 'Android app only';
  else {
    let st = 'unavailable';
    try { st = (await LocalAI.status()).status; } catch (e) { /* not supported */ }
    if (!$('aiNano')) return;
    nano.innerHTML = {available: '<b class="inc">Ready</b>', downloadable: 'Model not downloaded', downloading: 'Downloading…', unavailable: 'Not supported on this phone'}[st];
    dl.classList.toggle('hidden', st !== 'downloadable');
    dl.onclick = async () => { try { await LocalAI.download(); toast('Downloading the model in the background'); setTimeout(refreshAiStatus, 4000); } catch (e) { toast(e.message, 'err'); } };
  }
  if (!syncReady()) cloud.textContent = 'Set up Google Sheets sync first';
  else if (!navigator.onLine) cloud.textContent = 'Offline';
  else {
    try {
      const r = await api({key: S.sync.key, action: 'aiStatus'});
      if ($('aiCloud')) cloud.innerHTML = r.configured ? `<b class="inc">Ready</b> · ${esc(r.model)}` : 'Add GEMINI_API_KEY in Apps Script';
    } catch (e) { if ($('aiCloud')) cloud.textContent = 'Update Code.gs in Apps Script'; }
  }
}
async function notifStatus() {
  if (!BankN) return null;
  try { return (await BankN.isEnabled()).enabled; } catch (e) { return null; }
}

/* ================= Quick add (natural language) ================= */
let LocalAI = null;          // Gemini Nano plugin (Android app)
let quickPending = [];       // items shown in the preview sheet
let quickSource = 'offline';
const SR = window.SpeechRecognition || window.webkitSpeechRecognition;

function quickCtx() {
  return {
    today: today(), defaultWallet: defaultWalletId(), learn: learnedCat,
    wallets: live('wallets').map(({id, name}) => ({id, name})),
    categories: live('categories').map(({id, name, type}) => ({id, name, type}))
  };
}

function aiPrompt(text) {
  const cats = t => live('categories').filter(c => c.type === t).map(c => c.name).join(', ');
  return `You turn a short note about money (Vietnamese or English) into transactions for a personal finance app.
Today is ${today()} (${WD_LONG[new Date().getDay()]}). Currency: VND. "k", "nghìn", "ngàn" = x1,000. "tr", "triệu", "củ" = x1,000,000. "1tr2" = 1,200,000.
Expense categories: ${cats('expense')}.
Income categories: ${cats('income')}.
Wallets: ${live('wallets').map(w => w.name).join(', ')}. If no wallet is mentioned, use "${walletName(defaultWalletId())}".
Rules: one item per amount spent or received. If the user paid only a share of a bill, use the user's share. Moving money between the user's own wallets is type "transfer" with "wallet" (from) and "toWallet" (to). "date" is YYYY-MM-DD; resolve words like "yesterday", "hôm qua", "thứ 7". "note" is a short description in the user's own words and language. Pick "category" exactly from the lists above.
Answer with JSON only, no explanation:
{"items":[{"type":"expense|income|transfer","amount":0,"category":"","wallet":"","toWallet":"","date":"YYYY-MM-DD","note":""}]}
Note: «${String(text).replace(/[«»]/g, '').slice(0, 500)}»`;
}

function extractJson(text) {
  const m = String(text || '').match(/\{[\s\S]*\}/);
  try { return m ? JSON.parse(m[0]) : null; } catch (e) { return null; }
}

/** Validate AI output and map names → ids. */
function mapAiItems(obj) {
  const items = obj && Array.isArray(obj.items) ? obj.items : [];
  const norm = x => BankParser.fold(String(x || '')).toLowerCase().trim();
  const findBy = (list, name) => list.find(x => norm(x.name) === norm(name)) || (name ? list.find(x => norm(x.name).includes(norm(name)) || norm(name).includes(norm(x.name))) : null);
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
    if (!items.length) { openTxForm(null, null, {note: text}); toast('No amount found – please fill in the details', 'err'); return; }
    if ($('quickIn')) $('quickIn').value = '';
    quickPending = items.map((it, i) => ({...it, _qid: 'q' + Date.now() + i}));
    quickSource = source;
    openQuickPreview();
  } finally { if (form) form.classList.remove('busy'); }
}

function openQuickPreview() {
  const badge = {offline: '⚡ Understood offline', nano: '✨ Gemini Nano · on-device', cloud: '✨ Gemini · online'}[quickSource];
  const draw = () => {
    $('qpList').innerHTML = quickPending.map(it => {
      const c = it.type === 'transfer' ? {icon: '🔁', color: '#3b82f6', name: 'Transfer'} : catOf(it.categoryId);
      const where = it.type === 'transfer' ? walletName(it.walletId) + ' → ' + walletName(it.toWalletId) : walletName(it.walletId);
      const catLabel = it.type === 'transfer' || it.categoryId ? c.name : '⚠️ choose a category';
      return `<div class="ib" data-q="${esc(it._qid)}">
        <div class="tx" style="cursor:default"><div class="ico" style="background:${safeColor(c.color)}1f">${esc(c.icon)}</div>
          <div class="mid"><div class="name">${esc(it.note || c.name)}</div><div class="sub">${esc(catLabel)} · ${esc(where)} · ${fmtDate(it.date)}</div></div>
          <div class="amt ${it.type === 'income' ? 'inc' : it.type === 'transfer' ? 'tr' : ''}">${it.type === 'income' ? '+' : it.type === 'transfer' ? '' : '−'}${fmt(it.amount)}</div></div>
        <div class="ib-act"><button class="btn sm" data-qx="del">Remove</button><button class="btn sm" data-qx="edit">Edit</button></div>
      </div>`; }).join('');
  };
  const n = quickPending.length;
  openModal(`<h3>Add ${n} transaction${n > 1 ? 's' : ''}?</h3>
    <span class="badge">${badge}</span>
    <div id="qpList" style="margin-top:8px"></div>
    <div class="actions"><button class="btn" id="mCancel">Cancel</button><button class="btn pri" id="qpSave">Save${n > 1 ? ' all' : ''}</button></div>`);
  draw();
  $('mCancel').onclick = () => { quickPending = []; closeModal(); };
  $('qpSave').onclick = () => {
    quickPending.forEach(it => {
      const {_qid, ...tx} = it;
      if (tx.type !== 'transfer' && !tx.categoryId) tx.categoryId = guessCat(tx.note, tx.type);
      upsert('transactions', {...tx, createdAt: stamp()}, 't');
    });
    const k = quickPending.length; quickPending = [];
    commit(`${k} transaction${k > 1 ? 's' : ''} added`);
  };
  $('qpList').onclick = e => {
    const b = e.target.closest('[data-qx]'); if (!b) return;
    const id = b.closest('[data-q]').dataset.q, it = quickPending.find(q => q._qid === id);
    if (b.dataset.qx === 'del') { quickPending = quickPending.filter(q => q._qid !== id); if (quickPending.length) openQuickPreview(); else closeModal(); }
    else openTxForm(null, null, it);
  };
}

function startVoice() {
  if (!SR) return;
  const btn = $('micBtn'), input = $('quickIn');
  const rec = new SR();
  rec.lang = 'vi-VN'; rec.interimResults = true; rec.maxAlternatives = 1;
  btn.classList.add('rec');
  rec.onresult = e => { input.value = [...e.results].map(r => r[0].transcript).join(''); };
  rec.onerror = e => { if (e.error !== 'no-speech' && e.error !== 'aborted') toast('Voice input: ' + e.error, 'err'); };
  rec.onend = () => { btn.classList.remove('rec'); if (input.value.trim()) processQuick(input.value); };
  try { rec.start(); } catch (e) { btn.classList.remove('rec'); }
}

/* ================= Modals & forms ================= */
function openModal(html) { $('modalBody').innerHTML = html; $('modal').classList.remove('hidden'); }
function closeModal() { $('modal').classList.add('hidden'); $('modalBody').innerHTML = ''; }
function walletOpts(sel) { return live('wallets').map(w => `<option value="${esc(w.id)}" ${w.id === sel ? 'selected' : ''}>${esc(w.icon)} ${esc(w.name)}</option>`).join(''); }
function actionsHtml(isEdit) {
  return `<div class="actions">${isEdit ? '<button class="btn danger" id="mDel">Delete</button>' : ''}
    <button class="btn" id="mCancel">Cancel</button><button class="btn pri" id="mSave">Save</button></div>`;
}
function bindActions(onSave, onDelete) {
  $('mCancel').onclick = closeModal;
  $('mSave').onclick = onSave;
  const b = $('mDel'); if (!b || !onDelete) return;
  b.onclick = () => { // tap twice to avoid accidental deletes
    if (b.dataset.armed) { onDelete(); return; }
    b.dataset.armed = '1'; b.textContent = 'Tap again';
    setTimeout(() => { delete b.dataset.armed; b.textContent = 'Delete'; }, 3000);
  };
}
function emojiPicker(id, val) {
  return `<input id="${id}" value="${esc(val)}" maxlength="8" style="width:72px;text-align:center;font-size:22px">
    <div class="emojis" data-for="${id}">${EMOJIS.map(e => `<button type="button">${e}</button>`).join('')}</div>`;
}

function openTxForm(t, defDate, draft) {
  const wallets = live('wallets');
  if (!wallets.length) { toast('Create at least one wallet first', 'err'); go('settings'); return; }
  const isEdit = !!t;
  const d = draft || {};
  const s = {type: t ? t.type : (d.type || 'expense'), categoryId: t ? t.categoryId : (d.categoryId || '')};
  const toDefault = d.toWalletId || '';
  const w0 = d.walletId || defaultWalletId();
  const w1 = (wallets.find(w => w.id !== w0) || wallets[0]).id;
  openModal(`<h3>${isEdit ? 'Edit' : draft ? 'Review' : 'New'} transaction</h3>
    <div class="seg" id="tType">${['expense', 'income', 'transfer'].map(k => `<button type="button" data-type="${k}">${TYPE_LABEL[k]}</button>`).join('')}</div>
    <label class="f">Amount (${CURRENCY})</label>
    <input id="tAmt" class="money" inputmode="numeric" placeholder="0" value="${moneyStr(t ? t.amount : d.amount)}">
    <div id="tCatWrap"><label class="f">Category</label><div class="catgrid" id="tCats"></div></div>
    <label class="f" id="tWalletLbl">Wallet</label><select id="tWallet">${walletOpts(t ? t.walletId : w0)}</select>
    <div id="tToWrap"><label class="f">To wallet</label><select id="tTo">${walletOpts(t && t.toWalletId ? t.toWalletId : (toDefault || w1))}</select></div>
    <label class="f">Date</label><input id="tDate" type="date" value="${t ? t.date : (d.date || defDate || today())}">
    <label class="f">Note</label><input id="tNote" maxlength="500" placeholder="Optional" value="${esc(t ? t.note : (d.note || ''))}">
    ${actionsHtml(isEdit)}`);
  bindMoney($('tAmt'));
  const refresh = () => {
    $('tType').querySelectorAll('button').forEach(b => b.classList.toggle('on', b.dataset.type === s.type));
    const tr = s.type === 'transfer';
    $('tCatWrap').classList.toggle('hidden', tr);
    $('tToWrap').classList.toggle('hidden', !tr);
    $('tWalletLbl').textContent = tr ? 'From wallet' : 'Wallet';
    const cats = live('categories').filter(c => c.type === s.type);
    if (!tr && !cats.some(c => c.id === s.categoryId)) s.categoryId = cats[0] ? cats[0].id : '';
    $('tCats').innerHTML = cats.map(c => `<button type="button" data-pick="${esc(c.id)}" class="${c.id === s.categoryId ? 'on' : ''}"><span>${esc(c.icon)}</span>${esc(c.name)}</button>`).join('')
      || '<div class="muted">No categories – add some in Settings</div>';
  };
  $('tType').onclick = e => { const b = e.target.closest('[data-type]'); if (b) { s.type = b.dataset.type; refresh(); } };
  $('tCats').onclick = e => { const b = e.target.closest('[data-pick]'); if (b) { s.categoryId = b.dataset.pick; refresh(); } };
  refresh();
  if (!isEdit && !draft) setTimeout(() => $('tAmt').focus(), 80);
  bindActions(() => {
    const tr = s.type === 'transfer';
    const tx = {
      id: t ? t.id : '', createdAt: t ? t.createdAt : stamp(), type: s.type, amount: parseMoney($('tAmt').value),
      categoryId: tr ? '' : s.categoryId, walletId: $('tWallet').value, toWalletId: tr ? $('tTo').value : '',
      date: $('tDate').value, note: $('tNote').value.trim()
    };
    if (!(tx.amount > 0)) return toast('Enter an amount', 'err');
    if (!tr && !tx.categoryId) return toast('Choose a category', 'err');
    if (tr && tx.walletId === tx.toWalletId) return toast('Choose two different wallets', 'err');
    if (!/^\d{4}-\d{2}-\d{2}$/.test(tx.date)) return toast('Choose a date', 'err');
    upsert('transactions', tx, 't');
    if (draft && draft.id) removeInbox(draft.id);
    const fromQuick = draft && draft._qid;
    if (fromQuick) quickPending = quickPending.filter(q => q._qid !== draft._qid);
    commit(isEdit ? 'Updated' : 'Transaction added');
    if (fromQuick && quickPending.length) openQuickPreview();
  }, isEdit && (() => { softDelete('transactions', t.id); commit('Transaction deleted'); }));
}

function openWalletForm(w) {
  openModal(`<h3>${w ? 'Edit' : 'New'} wallet</h3>
    <label class="f">Wallet name</label><input id="wName" maxlength="40" placeholder="e.g. Chase, PayPal…" value="${esc(w ? w.name : '')}">
    <label class="f">Opening balance (${CURRENCY})</label><input id="wInit" class="money" data-neg="1" placeholder="0" value="${w && w.initial ? (w.initial < 0 ? '-' : '') + moneyStr(Math.abs(w.initial)) : ''}">
    <div class="hint">The balance when you started using the app. Start with “-” for debt (e.g. a credit card).</div>
    <label class="f">Icon</label>${emojiPicker('wIcon', w ? w.icon : '💳')}
    ${actionsHtml(!!w)}`);
  bindMoney($('wInit'));
  bindActions(() => {
    const name = $('wName').value.trim();
    if (!name) return toast('Enter a wallet name', 'err');
    if (live('wallets').some(x => x.name === name && (!w || x.id !== w.id))) return toast('A wallet with this name already exists', 'err');
    upsert('wallets', {id: w ? w.id : '', name, initial: parseMoney($('wInit').value), icon: $('wIcon').value.trim() || '💳'}, 'w');
    commit('Wallet saved');
  }, w && (() => {
    if (live('transactions').some(t => t.walletId === w.id || t.toWalletId === w.id)) return toast('This wallet has transactions and cannot be deleted', 'err');
    softDelete('wallets', w.id); commit('Wallet deleted');
  }));
}

function openCatForm(c, type) {
  const s = {type: c ? c.type : (type || 'expense')};
  const used = c && live('transactions').some(t => t.categoryId === c.id);
  openModal(`<h3>${c ? 'Edit' : 'New'} category</h3>
    <div class="seg" id="cType">${['expense', 'income'].map(k => `<button type="button" data-type="${k}">${k === 'expense' ? 'Expense' : 'Income'}</button>`).join('')}</div>
    ${used ? '<div class="hint">This category has transactions, so its type can’t be changed.</div>' : ''}
    <label class="f">Category name</label><input id="cName" maxlength="30" value="${esc(c ? c.name : '')}">
    <label class="f">Icon</label>${emojiPicker('cIcon', c ? c.icon : '📦')}
    <label class="f">Color</label><input id="cColor" type="color" value="${safeColor(c ? c.color : '#0f766e')}">
    ${actionsHtml(!!c)}`);
  const refresh = () => $('cType').querySelectorAll('button').forEach(b => b.classList.toggle('on', b.dataset.type === s.type));
  $('cType').onclick = e => { const b = e.target.closest('[data-type]'); if (b && !used) { s.type = b.dataset.type; refresh(); } };
  refresh();
  bindActions(() => {
    const name = $('cName').value.trim();
    if (!name) return toast('Enter a category name', 'err');
    if (live('categories').some(x => x.name === name && (!c || x.id !== c.id))) return toast('A category with this name already exists', 'err');
    const rec = upsert('categories', {id: c ? c.id : '', name, type: s.type, icon: $('cIcon').value.trim() || '📦', color: $('cColor').value}, 'c');
    if (rec.type === 'income') live('budgets').filter(b => b.categoryId === rec.id).forEach(b => softDelete('budgets', b.id));
    commit('Category saved');
  }, c && (() => {
    if (used) return toast('This category has transactions and cannot be deleted', 'err');
    live('budgets').filter(b => b.categoryId === c.id).forEach(b => softDelete('budgets', b.id));
    softDelete('categories', c.id); commit('Category deleted');
  }));
}

function openBudgetForm(b) {
  const usedCats = live('budgets').filter(x => !b || x.id !== b.id).map(x => x.categoryId);
  const cats = live('categories').filter(c => c.type === 'expense' && !usedCats.includes(c.id));
  if (!cats.length) { toast('Every expense category already has a budget', 'err'); return; }
  openModal(`<h3>${b ? 'Edit' : 'New'} budget</h3>
    <label class="f">Expense category</label>
    <select id="bCat">${cats.map(c => `<option value="${esc(c.id)}" ${b && b.categoryId === c.id ? 'selected' : ''}>${esc(c.icon)} ${esc(c.name)}</option>`).join('')}</select>
    <label class="f">Monthly limit (${CURRENCY})</label><input id="bLimit" class="money" inputmode="numeric" placeholder="0" value="${moneyStr(b && b.limit)}">
    ${actionsHtml(!!b)}`);
  bindMoney($('bLimit'));
  bindActions(() => {
    const limit = parseMoney($('bLimit').value);
    if (!(limit > 0)) return toast('Enter a limit', 'err');
    upsert('budgets', {id: b ? b.id : '', categoryId: $('bCat').value, limit}, 'b');
    commit('Budget saved');
  }, b && (() => { softDelete('budgets', b.id); commit('Budget deleted'); }));
}

/* ================= Events ================= */
$('prevM').onclick = () => { curMonth = shiftMonth(curMonth, -1); render(); };
$('nextM').onclick = () => { curMonth = shiftMonth(curMonth, 1); render(); };
$('fab').onclick = () => openTxForm(null, tab === 'activity' && actView === 'calendar' ? selDay : null);
document.querySelectorAll('nav.tabs button[data-tab]').forEach(b => {
  const t = b.dataset.tab; b.innerHTML = svg(t) + ({home: 'Home', activity: 'Activity', insights: 'Insights', settings: 'Settings'})[t];
});
$('fab').innerHTML = svg('plus');
$('monthLabel').onclick = openMonthPicker;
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

// Auto-sync: when the connection comes back, when the app is reopened, and every 5 minutes
window.addEventListener('online', () => { setSyncUI(); sync(false); });
window.addEventListener('offline', setSyncUI);
document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'visible') sync(false); });
setInterval(() => sync(false), 5 * 60 * 1000);

/* ================= Start-up ================= */
(async function init() {
  try {
    const saved = await idb.get('state');
    if (saved) {
      S = Object.assign(S, saved);
      S.sync = Object.assign({url: '', key: '', serverTs: 0, lastSync: 0, lastError: ''}, saved.sync);
      S.prefs = Object.assign({defaultWallet: 'w_bank'}, saved.prefs);
      S.inbox = saved.inbox || []; S.inboxSeen = saved.inboxSeen || [];
    }
  } catch (e) { toast('Could not read on-device data: ' + e.message, 'err'); }
  ensureSeed();
  persist();
  render(); setSyncUI();
  if (navigator.storage && navigator.storage.persist) navigator.storage.persist().catch(() => {});
  // Shared from another app (Android share sheet → "Finance"): read it as a bank message
  const q = new URLSearchParams(location.search);
  if (q.get('share_text') || q.get('share_title')) {
    const ok = addToInbox({title: q.get('share_title') || '', text: q.get('share_text') || '', source: 'share'});
    history.replaceState(null, '', location.pathname);
    persist(); render();
    if (ok) openInbox(); else toast('No transaction found in the shared text', 'err');
  }
  initNative();
  if ('serviceWorker' in navigator && location.protocol.startsWith('http') && !isNative()) {
    const hadController = !!navigator.serviceWorker.controller;
    navigator.serviceWorker.register('sw.js').catch(() => {});
    // A new version was downloaded in the background → tell the user to reopen the app
    navigator.serviceWorker.addEventListener('controllerchange', () => {
      if (hadController) toast('A new version is available – close and reopen the app to update');
    });
  }
  sync(false);
})();
