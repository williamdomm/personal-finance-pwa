// Regenerates the README screenshots in docs/screenshots/ with demo data.
// Usage: (cd web && python3 -m http.server 8765) & node scripts/screenshots.mjs http://localhost:8765/ docs/screenshots
// Needs Node 22+ and Chrome (set CHROME=/path/to/chrome on Linux). Uses a throwaway browser profile.
import {spawn} from 'node:child_process';
import {writeFileSync, mkdtempSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';

const [,, url, outDir] = process.argv;
const CHROME = process.env.CHROME || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
const port = 9333;
const chrome = spawn(CHROME, ['--headless=new', `--remote-debugging-port=${port}`, `--user-data-dir=${mkdtempSync(join(tmpdir(), 'pfshot-'))}`,
  '--no-first-run', '--hide-scrollbars', '--lang=en-US', 'about:blank'], {stdio: 'ignore'});
const sleep = ms => new Promise(r => setTimeout(r, ms));
let tabs;
for (let i = 0; i < 50; i++) { try { tabs = await (await fetch(`http://127.0.0.1:${port}/json`)).json(); break; } catch { await sleep(200); } }
const ws = new WebSocket(tabs.find(t => t.type === 'page').webSocketDebuggerUrl);
await new Promise(r => ws.onopen = r);
let seq = 0; const pend = {};
ws.onmessage = e => { const m = JSON.parse(e.data); if (m.id && pend[m.id]) { pend[m.id](m); delete pend[m.id]; } };
const cmd = (method, params = {}) => new Promise(r => { const id = ++seq; pend[id] = r; ws.send(JSON.stringify({id, method, params})); });
const ev = async expr => { const r = await cmd('Runtime.evaluate', {expression: expr, awaitPromise: true, returnByValue: true});
  if (r.result?.exceptionDetails) throw new Error(JSON.stringify(r.result.exceptionDetails)); return r.result?.result?.value; };

await cmd('Emulation.setDeviceMetricsOverride', {width: 390, height: 844, deviceScaleFactor: 2, mobile: true});
await cmd('Emulation.setUserAgentOverride', {userAgent: 'Mozilla/5.0 (Linux; Android 14; SM-S921B) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Mobile Safari/537.36', acceptLanguage: 'en-US'});
await cmd('Page.enable');
await cmd('Page.navigate', {url}); await sleep(2500);

// Demo data: two months of realistic Vietnamese spending
await ev(`(async () => {
  const d0 = new Date(); const D = n => { const d = new Date(d0); d.setDate(d.getDate() - n); return d.getFullYear()+'-'+pad(d.getMonth()+1)+'-'+pad(d.getDate()); };
  S.wallets.push({id:'w_momo', name:'MoMo', initial:0, icon:'📱', updatedAt:1, deleted:0});
  const add = (n, type, cat, amt, w, note) => upsert('transactions', {type, amount:amt, categoryId:cat, walletId:w, toWalletId:'', date:D(n), note, createdAt:stamp()}, 't');
  for (const m of [0, 30, 60]) {
    add(m + 0 + (m ? 0 : 0), 'income', 'c_salary', 28000000, 'w_bank', 'Salary');
    if (m) add(m + 5, 'income', 'c_bonus', 3000000, 'w_bank', 'Project bonus');
    add(m + 1, 'expense', 'c_housing', 7500000, 'w_bank', 'Rent');
    add(m + 3, 'expense', 'c_bills', 1250000, 'w_bank', 'Electricity & water');
    add(m + 4, 'expense', 'c_bills', 250000, 'w_momo', 'Internet');
    add(m + 8, 'expense', 'c_shopping', m ? 1890000 : 1450000, 'w_bank', 'Shopee');
    add(m + 12, 'expense', 'c_entertainment', 360000, 'w_momo', 'Movies');
    add(m + 15, 'expense', 'c_health', 420000, 'w_cash', 'Pharmacy');
    add(m + 18, 'expense', 'c_family', 2000000, 'w_bank', 'Parents');
  }
  const foods = [['Phở',45000],['Coffee',35000],['Lunch',65000],['Bún chả',50000],['Milk tea',55000],['Dinner',180000]];
  for (let n = 0; n < 60; n++) {
    const f = foods[n % foods.length]; add(n, 'expense', 'c_food', f[1], n % 3 ? 'w_cash' : 'w_momo', f[0]);
    if (n % 4 === 1) add(n, 'expense', 'c_transport', n % 8 === 1 ? 90000 : 32000, 'w_momo', n % 8 === 1 ? 'Fuel' : 'Grab');
  }
  add(2, 'transfer', '', 2000000, 'w_bank', ''); S.transactions[S.transactions.length-1].toWalletId = 'w_cash';
  S.wallets.find(w => w.id==='w_cash').initial = 6000000; S.wallets.find(w => w.id==='w_bank').initial = 42000000;
  S.wallets.find(w => w.id==='w_momo').initial = 5000000;
  upsert('budgets', {categoryId:'c_food', limit:4000000}, 'b');
  upsert('budgets', {categoryId:'c_transport', limit:1000000}, 'b');
  upsert('budgets', {categoryId:'c_shopping', limit:1500000}, 'b');
  upsert('budgets', {categoryId:'c_entertainment', limit:1000000}, 'b');
  S.prefs.lang = 'en'; S.prefs.theme = 'light';
  await persist();
})()`);
await cmd('Page.reload'); await sleep(2500);

const shot = async (name, setup, wait = 900, bubble = false) => {
  await ev(`(async () => { const BUBBLE = ${bubble}; closeModal && closeModal(); window.scrollTo(0,0); curMonth = shiftMonth(today().slice(0,7), -1); selDay = curMonth + '-14'; $('bubble').style.display = BUBBLE ? '' : 'none'; ${setup} })()`); await sleep(wait);
  const r = await cmd('Page.captureScreenshot', {format: 'webp', quality: 82});
  writeFileSync(join(outDir, name + '.webp'), Buffer.from(r.result.data, 'base64')); console.log('saved', name);
};
const theme = t => `S.prefs.theme='${t}'; applyTheme();`;

await shot('overview', `${theme('light')} go('home');`);
await shot('transactions', `actView='list'; go('activity');`);
await shot('calendar', `actView='calendar'; go('activity');`);
await shot('reports', `insView='reports'; go('insights');`, 1500);
await shot('budgets', `insView='budgets'; go('insights');`);
await shot('settings', `go('settings');`);
await shot('quick-add', `go('home'); S.prefs.quickMode='quick'; openQuickSheet();`, 1000);
await shot('add-transaction', `go('home'); openTxForm(null);`, 1000);
await shot('dark', `${theme('dark')} go('home');`, 1200, true);
ws.close(); chrome.kill();
process.exit(0);
