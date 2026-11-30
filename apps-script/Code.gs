/**
 * PERSONAL FINANCE – SYNC API (Google Apps Script)
 * ------------------------------------------------
 * The phone app runs 100% offline. When it's online, it sends its changes here
 * and receives changes made on other devices. The Google Sheet is the cloud copy.
 *
 * Merge rule: every record has `updatedAt` (time of last edit). The newer version wins.
 * Deleting = setting `deleted = 1`, so other devices learn about the deletion too.
 */

// [field, column label, number format]. Fields starting with "_" are display-only columns filled in by the server.
const TABLES = {
  transactions: { sheet: 'Transactions', cols: [
    ['id', 'ID', '@'], ['date', 'Date', 'yyyy-mm-dd'], ['type', 'Type (expense/income/transfer)', '@'],
    ['amount', 'Amount', '#,##0'], ['_category', 'Category', '@'], ['_wallet', 'Wallet', '@'],
    ['_toWallet', 'To wallet', '@'], ['note', 'Note', '@'],
    ['categoryId', 'Category ID', '@'], ['walletId', 'Wallet ID', '@'], ['toWalletId', 'To wallet ID', '@'],
    ['createdAt', 'Created at', '@'], ['updatedAt', 'updatedAt', '0'], ['deleted', 'Deleted', '0'], ['syncedAt', 'syncedAt', '0']
  ]},
  wallets: { sheet: 'Wallets', cols: [
    ['id', 'ID', '@'], ['name', 'Wallet', '@'], ['initial', 'Opening balance', '#,##0'], ['icon', 'Icon', '@'],
    ['updatedAt', 'updatedAt', '0'], ['deleted', 'Deleted', '0'], ['syncedAt', 'syncedAt', '0']
  ]},
  categories: { sheet: 'Categories', cols: [
    ['id', 'ID', '@'], ['name', 'Category', '@'], ['type', 'Type (expense/income)', '@'], ['icon', 'Icon', '@'],
    ['color', 'Color', '@'], ['updatedAt', 'updatedAt', '0'], ['deleted', 'Deleted', '0'], ['syncedAt', 'syncedAt', '0']
  ]},
  budgets: { sheet: 'Budgets', cols: [
    ['id', 'ID', '@'], ['_category', 'Category', '@'], ['limit', 'Monthly limit', '#,##0'], ['categoryId', 'Category ID', '@'],
    ['updatedAt', 'updatedAt', '0'], ['deleted', 'Deleted', '0'], ['syncedAt', 'syncedAt', '0']
  ]}
};
const NUMERIC = ['amount', 'initial', 'limit', 'updatedAt', 'deleted', 'syncedAt'];

/* ============ Setup ============ */

/** Run once: creates the sheets and generates your SYNC KEY (see the Execution log). */
function setup() {
  Object.keys(TABLES).forEach(sheet_);
  const props = PropertiesService.getScriptProperties();
  let key = props.getProperty('SYNC_KEY');
  if (!key) {
    key = Utilities.getUuid().replace(/-/g, '').slice(0, 16);
    props.setProperty('SYNC_KEY', key);
  }
  Logger.log('Your SYNC KEY: ' + key);
  Logger.log('Google Sheet: ' + SpreadsheetApp.getActive().getUrl());
}

/** Show the sync key again. */
function showSyncKey() {
  Logger.log('SYNC KEY: ' + PropertiesService.getScriptProperties().getProperty('SYNC_KEY'));
}

/**
 * AI (optional): add your free Gemini API key from https://aistudio.google.com/apikey as a Script property:
 *   Project Settings (⚙️) → Script properties → Add property → GEMINI_API_KEY = <your key>
 * Optional: GEMINI_MODEL (default: gemini-flash-lite-latest). Then run testGemini to check it works.
 */
function testGemini() {
  const r = ai_({prompt: 'Return only this JSON: {"items":[{"type":"expense","amount":45000,"category":"Food & Drinks","note":"test"}]}'});
  Logger.log(JSON.stringify(r));
}

/** Generate a new sync key (if you think it leaked). Every device must enter the new key. */
function rotateSyncKey() {
  PropertiesService.getScriptProperties().deleteProperty('SYNC_KEY');
  setup();
}

/* ============ Web API ============ */

function doGet() {
  return json_({ ok: true, app: 'personal-finance-sync', message: 'Sync API is running' });
}

function doPost(e) {
  let body;
  try { body = JSON.parse(e.postData.contents); } catch (err) { return json_({ ok: false, error: 'Invalid request body' }); }
  const key = PropertiesService.getScriptProperties().getProperty('SYNC_KEY');
  if (!key) return json_({ ok: false, error: 'The setup function has not been run in Apps Script yet' });
  if (String(body.key || '') !== key) return json_({ ok: false, error: 'Wrong sync key' });
  try {
    if (body.action === 'ping') return json_({ ok: true });
    if (body.action === 'sync') return json_(sync_(body));
    if (body.action === 'ai') return json_(ai_(body));
    if (body.action === 'aiStatus') return json_(aiStatus_());
    return json_({ ok: false, error: 'Unknown action' });
  } catch (err) {
    return json_({ ok: false, error: String(err && err.message || err) });
  }
}

function json_(o) {
  return ContentService.createTextOutput(JSON.stringify(o)).setMimeType(ContentService.MimeType.JSON);
}

/* ============ AI (Gemini API) ============ */

const DEFAULT_MODEL = 'gemini-flash-lite-latest';

function aiStatus_() {
  const props = PropertiesService.getScriptProperties();
  return { ok: true, configured: !!props.getProperty('GEMINI_API_KEY'), model: props.getProperty('GEMINI_MODEL') || DEFAULT_MODEL };
}

/** body.prompt is built by the app (the user's sentence + category / wallet names). Returns { ok, result: <parsed JSON> }. */
function ai_(body) {
  const props = PropertiesService.getScriptProperties();
  const key = props.getProperty('GEMINI_API_KEY');
  if (!key) return { ok: false, error: 'AI is not set up: add GEMINI_API_KEY in Apps Script → Project Settings → Script properties' };
  const prompt = String(body.prompt || '').slice(0, 6000);
  if (!prompt) return { ok: false, error: 'Empty prompt' };
  const model = props.getProperty('GEMINI_MODEL') || DEFAULT_MODEL;
  const res = UrlFetchApp.fetch('https://generativelanguage.googleapis.com/v1beta/models/' + encodeURIComponent(model) + ':generateContent', {
    method: 'post',
    contentType: 'application/json',
    headers: { 'x-goog-api-key': key },
    muteHttpExceptions: true,
    payload: JSON.stringify({
      contents: [{ role: 'user', parts: [{ text: prompt }] }],
      generationConfig: { responseMimeType: 'application/json' }
    })
  });
  const code = res.getResponseCode();
  let data;
  try { data = JSON.parse(res.getContentText()); } catch (e) { data = {}; }
  if (code !== 200) {
    const msg = (data.error && data.error.message) || ('HTTP ' + code);
    return { ok: false, error: code === 429 ? 'AI limit reached, try again in a minute' : 'Gemini error: ' + msg };
  }
  const parts = (((data.candidates || [])[0] || {}).content || {}).parts || [];
  const text = parts.map(function (p) { return p.text || ''; }).join('');
  const m = text.match(/\{[\s\S]*\}/);
  if (!m) return { ok: false, error: 'AI returned no JSON' };
  try { return { ok: true, result: JSON.parse(m[0]), model: model }; }
  catch (e) { return { ok: false, error: 'AI returned invalid JSON' }; }
}

/* ============ Sync ============ */

function sync_(body) {
  const lock = LockService.getScriptLock();
  lock.waitLock(30000);
  try {
    const props = PropertiesService.getScriptProperties();
    const last = Number(props.getProperty('LAST_TS') || 0);
    const now = Math.max(Date.now(), last + 1);
    const since = Number(body.since) || 0;
    const changes = body.changes || {};
    const T = {};
    let wrote = false;

    Object.keys(TABLES).forEach(function (t) { T[t] = load_(t); });

    // 1) Apply changes from the device: a newer updatedAt overwrites the stored row
    Object.keys(TABLES).forEach(function (t) {
      (changes[t] || []).forEach(function (raw) {
        const rec = clean_(t, raw);
        if (!rec) return;
        const idx = T[t].index[rec.id];
        if (idx !== undefined && Number(T[t].rows[idx].updatedAt) >= rec.updatedAt) return;
        rec.syncedAt = now;
        if (idx !== undefined) T[t].rows[idx] = rec;
        else { T[t].index[rec.id] = T[t].rows.length; T[t].rows.push(rec); }
        T[t].dirty = true;
        wrote = true;
      });
    });

    // 2) Fill in the human-readable name columns & write back
    if (wrote) {
      const cat = nameMap_(T.categories.rows), wal = nameMap_(T.wallets.rows);
      T.transactions.rows.forEach(function (r) {
        r._category = cat[r.categoryId] || ''; r._wallet = wal[r.walletId] || ''; r._toWallet = wal[r.toWalletId] || '';
      });
      T.budgets.rows.forEach(function (r) { r._category = cat[r.categoryId] || ''; });
      T.transactions.dirty = T.budgets.dirty = true;
      Object.keys(TABLES).forEach(function (t) { if (T[t].dirty) save_(t, T[t].rows); });
      props.setProperty('LAST_TS', String(now));
    }

    // 3) Return every record changed since this device's previous sync
    const out = {};
    Object.keys(TABLES).forEach(function (t) {
      out[t] = T[t].rows.filter(function (r) { return Number(r.syncedAt) > since; }).map(public_);
    });
    return { ok: true, serverTs: wrote ? now : last, changes: out };
  } finally {
    lock.releaseLock();
  }
}

function clean_(t, r) {
  if (!r || typeof r.id !== 'string' || !/^[A-Za-z][\w-]{2,60}$/.test(r.id)) return null;
  const o = {};
  TABLES[t].cols.forEach(function (c) {
    const f = c[0];
    if (f.charAt(0) === '_' || f === 'syncedAt') return;
    let v = r[f];
    if (NUMERIC.indexOf(f) >= 0) v = Number(v) || 0;
    else v = v === undefined || v === null ? '' : String(v).slice(0, 500);
    o[f] = v;
  });
  if (t === 'transactions' && o.date && !/^\d{4}-\d{2}-\d{2}$/.test(o.date)) return null;
  if (!o.updatedAt) return null;
  return o;
}

function public_(r) {
  const o = {};
  Object.keys(r).forEach(function (k) { if (k.charAt(0) !== '_') o[k] = r[k]; });
  return o;
}

function nameMap_(rows) {
  const m = {};
  rows.forEach(function (r) { m[r.id] = r.name + (Number(r.deleted) ? ' (deleted)' : ''); });
  return m;
}

/* ============ Sheet read / write ============ */

function sheet_(t) {
  const def = TABLES[t];
  const ss = SpreadsheetApp.getActive();
  let sh = ss.getSheetByName(def.sheet);
  if (!sh) {
    sh = ss.insertSheet(def.sheet);
    sh.getRange(1, 1, 1, def.cols.length).setValues([def.cols.map(function (c) { return c[1]; })])
      .setFontWeight('bold').setBackground('#ccfbf1');
    sh.setFrozenRows(1);
    def.cols.forEach(function (c, i) { sh.getRange(2, i + 1, sh.getMaxRows() - 1, 1).setNumberFormat(c[2]); });
  }
  return sh;
}

function load_(t) {
  const def = TABLES[t], sh = sheet_(t), tz = SpreadsheetApp.getActive().getSpreadsheetTimeZone();
  const last = sh.getLastRow();
  const rows = [], index = {};
  if (last >= 2) {
    sh.getRange(2, 1, last - 1, def.cols.length).getValues().forEach(function (v) {
      if (v[0] === '' || v[0] === null) return;
      const o = {};
      def.cols.forEach(function (c, i) {
        let x = v[i];
        if (x instanceof Date) x = Utilities.formatDate(x, tz, c[0] === 'date' ? 'yyyy-MM-dd' : 'yyyy-MM-dd HH:mm:ss');
        else if (NUMERIC.indexOf(c[0]) >= 0) x = Number(x) || 0;
        else x = x === null ? '' : String(x);
        o[c[0]] = x;
      });
      index[o.id] = rows.length;
      rows.push(o);
    });
  }
  return { rows: rows, index: index, dirty: false };
}

function save_(t, rows) {
  if (!rows.length) return;
  const def = TABLES[t], sh = sheet_(t);
  const need = rows.length + 1;
  if (need > sh.getMaxRows()) sh.insertRowsAfter(sh.getMaxRows(), need - sh.getMaxRows() + 500);
  const values = rows.map(function (r) {
    return def.cols.map(function (c) { const v = r[c[0]]; return v === undefined || v === null ? '' : v; });
  });
  sh.getRange(2, 1, values.length, def.cols.length).setValues(values);
}
