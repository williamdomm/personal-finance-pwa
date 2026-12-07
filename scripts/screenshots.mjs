// Regenerates the README screenshots in meta/design/screens/ with demo data.
// Usage: (cd web && python3 -m http.server 8765) & node scripts/screenshots.mjs http://localhost:8765/ meta/design/screens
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
// Demo mode (web/demo.js) seeds sample data in its own database; pin language and theme for stable shots.
await cmd('Page.navigate', {url: url + (url.includes('?') ? '&' : '?') + 'demo'}); await sleep(2500);
await ev(`(async () => { S.prefs.lang = 'en'; S.prefs.theme = 'light'; await persist(); })()`);
await cmd('Page.reload'); await sleep(4500);   // let the demo toast disappear

const shot = async (name, setup, wait = 900) => {
  await ev(`(async () => { closeModal && closeModal(); window.scrollTo(0,0); curMonth = shiftMonth(today().slice(0,7), -1); selDay = curMonth + '-14'; ${setup} })()`); await sleep(wait);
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
await shot('groups', `go('groups');`);
await shot('group', `curGroupId='g_dalat'; go('group');`);
await shot('split-expense', `curGroupId='g_dalat'; go('group'); openExpenseForm(grp()); $('eTitle').value = 'Hotpot dinner'; $('eAmt').value = '1,200,000'; $('eAmt').dispatchEvent(new Event('input')); document.activeElement.blur();`, 1000);
await shot('quick-add', `go('home'); S.prefs.quickMode='quick'; openQuickSheet();`, 1000);
await shot('add-transaction', `go('home'); openTxForm(null);`, 1000);
await shot('recurring', `go('recurring');`);
await shot('debts', `go('debts');`);
await shot('goals', `go('goals');`, 1400);
await shot('goal', `go('goals'); openGoalDetail('g_bike');`, 1400);
await shot('dark', `${theme('dark')} go('home');`, 1200);
ws.close(); chrome.kill();
process.exit(0);
