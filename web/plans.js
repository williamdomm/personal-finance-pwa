/* =====================================================================
   Recurring transactions, debts and savings goals – web demo version of the
   v2 features (FR-110–112). Kept in S.recurring / S.debts / S.goals (this
   browser only). Savings goals grow a potted plant: the same 10 species and
   growth stages as the app (apps/mobile/lib/ui/plans/widgets/goal_plant.dart).
   Loaded before app.js; uses its helpers (L, esc, fmt, openModal…) at call time.
   ===================================================================== */
'use strict';

let debtView = 'open';

/* ---------- pure helpers ---------- */
const pad2 = n => String(n).padStart(2, '0');
const isoOf = d => d.getFullYear() + '-' + pad2(d.getMonth() + 1) + '-' + pad2(d.getDate());
function occurrence(r, n) {
  const s = new Date(r.startDate + 'T00:00:00');
  if (r.freq === 'weekly') { s.setDate(s.getDate() + 7 * n); return isoOf(s); }
  const y = s.getFullYear() + (r.freq === 'yearly' ? n : 0), m = s.getMonth() + (r.freq === 'monthly' ? n : 0);
  const last = new Date(y, m + 1, 0).getDate();
  return isoOf(new Date(y, m, Math.min(s.getDate(), last)));
}
function nextOccurrence(r) { const t = today(); for (let n = 0; n < 1000; n++) { const d = occurrence(r, n); if (d >= t) return d; } return r.startDate; }
const debtPaid = d => d.payments.reduce((s, p) => s + p.amount, 0);
const debtLeft = d => Math.max(0, d.amount - debtPaid(d));
const openDebts = () => S.debts.filter(d => debtLeft(d) > 0);
const debtNet = () => openDebts().reduce((s, d) => s + (d.kind === 'lent' ? 1 : -1) * debtLeft(d), 0);
const goalSaved = g => g.deposits.reduce((s, d) => s + d.amount, 0);
const goalProgress = g => g.target > 0 ? Math.min(1, goalSaved(g) / g.target) : 0;
function goalPerMonth(g) {
  if (!g.deadline || goalSaved(g) >= g.target) return 0;
  const a = new Date(today()), b = new Date(g.deadline);
  const months = (b.getFullYear() - a.getFullYear()) * 12 + b.getMonth() - a.getMonth() - (b.getDate() >= a.getDate() ? 0 : 1);
  const left = g.target - goalSaved(g);
  return Math.ceil((months <= 0 ? left : left / months) / 1000) * 1000;
}
const SPECIES = ['sunflower', 'tulip', 'rose', 'daisy', 'lavender', 'lotus', 'cherry', 'apple', 'bonsai', 'cactus'];
function plantOf(id) { let h = 0; for (const c of id) h = (h * 31 + c.charCodeAt(0)) & 0x7fffffff; return SPECIES[h % SPECIES.length]; }

/* ---------- the plant (canvas port of GoalPlant) ---------- */
function drawPlant(cv, species, g) {
  const dpr = window.devicePixelRatio || 1, w = cv.clientWidth || +cv.getAttribute('width');
  cv.width = w * dpr; cv.height = w * dpr;
  const c = cv.getContext('2d'); c.setTransform(dpr, 0, 0, dpr, 0, 0); c.clearRect(0, 0, w, w);
  const dark = document.documentElement.dataset.theme === 'dark';
  const base = {x: w * .5, y: w * .74};
  const LEAF = '#34D399', LEAF_D = '#059669', STEM = '#10B981', TRUNK = '#8B5A2B';
  const fill = (col, fn) => { c.fillStyle = col; c.beginPath(); fn(); c.fill(); };
  const line = (x1, y1, x2, y2, col, lw) => { c.strokeStyle = col; c.lineWidth = lw; c.lineCap = 'round'; c.beginPath(); c.moveTo(x1, y1); c.lineTo(x2, y2); c.stroke(); };
  const circle = (x, y, r, col) => fill(col, () => c.arc(x, y, r, 0, Math.PI * 2));
  const oval = (x, y, ww, hh, col) => fill(col, () => c.ellipse(x, y, ww / 2, hh / 2, 0, 0, Math.PI * 2));
  const leaf = (x, y, ang, len, col) => { c.save(); c.translate(x, y); c.rotate(ang); fill(col, () => { c.moveTo(0, 0); c.quadraticCurveTo(len * .5, -len * .38, len, 0); c.quadraticCurveTo(len * .5, len * .38, 0, 0); }); c.restore(); };
  const petals = (x, y, n, r, wd, col) => { for (let i = 0; i < n; i++) { c.save(); c.translate(x, y); c.rotate(i * 2 * Math.PI / n); oval(0, -r * .62, wd * .7, r * .95, col); c.restore(); } };
  // pot
  const top = w * .76, bot = w * .97;
  fill('#D97757', () => { c.moveTo(w * .27, top); c.lineTo(w * .73, top); c.lineTo(w * .66, bot); c.quadraticCurveTo(w * .5, bot + w * .015, w * .34, bot); c.closePath(); });
  fill('#E8916E', () => c.roundRect(w * .23, top - w * .05, w * .54, w * .065, w * .02));
  oval(w * .5, top - w * .045, w * .46, w * .05, '#5B3A29');
  if (g <= .02) { oval(base.x, base.y - w * .005, w * .1, w * .065, '#B7791F'); return; }
  if (g < .12) {
    const t = (g - .02) / .1, h = w * (.05 + .1 * t), ty = base.y - h;
    line(base.x, base.y, base.x, ty, STEM, w * .025);
    leaf(base.x, ty, -2.4, w * (.06 + .05 * t), LEAF); leaf(base.x, ty, -.75, w * (.06 + .05 * t), LEAF); return;
  }
  const t = (g - .12) / .88;
  if (species === 'cherry' || species === 'apple') {
    const fruit = species === 'apple', h = w * (.14 + .22 * t), tx = base.x, ty = base.y - h;
    line(base.x, base.y, tx, ty, TRUNK, w * (.03 + .03 * t));
    line(base.x, base.y - h * .6, tx - w * .08 * t, ty - w * .02, TRUNK, w * .02);
    line(base.x, base.y - h * .7, tx + w * .09 * t, ty - w * .01, TRUNK, w * .02);
    const r = w * (.09 + .15 * t), cols = fruit ? ['#16A34A', '#22C55E', '#4ADE80'] : ['#F9A8D4', '#F472B6', '#FBCFE8'];
    [[0, -r * .55], [-r * .7, -r * .15], [r * .7, -r * .15], [-r * .35, -r * .9], [r * .4, -r * .85]].forEach(([dx, dy], i) => circle(tx + dx, ty + dy, r * (i ? .55 : .75), cols[i % 3]));
    if (t >= .55) {
      let seed = SPECIES.indexOf(species) * 97 + 1; const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
      const n = Math.ceil(8 * (t - .55) / .45);
      for (let i = 0; i < n; i++) {
        const a = rnd() * Math.PI * 2, d = rnd() * r * .85, x = tx + Math.cos(a) * d, y = ty - r * .45 + Math.sin(a) * d * .7;
        if (fruit) circle(x, y, w * .028, '#EF4444'); else { petals(x, y, 5, w * .035, w * .03, '#fff'); circle(x, y, w * .01, '#BE185D'); }
      }
    }
  } else if (species === 'bonsai') {
    const h = w * (.1 + .12 * t), tx = base.x + w * .02, ty = base.y - h;
    c.strokeStyle = TRUNK; c.lineWidth = w * (.03 + .02 * t); c.lineCap = 'round'; c.beginPath(); c.moveTo(base.x, base.y); c.quadraticCurveTo(base.x - w * .07, base.y - h * .5, tx, ty); c.stroke();
    const tiers = 1 + Math.min(2, Math.floor(t * 3));
    for (let i = 0; i < tiers; i++) {
      const cy = ty - i * w * .085, half = w * (.2 - i * .045) * (.6 + .4 * t);
      fill(i % 2 ? '#22C55E' : '#15803D', () => { c.moveTo(tx - half, cy + w * .02); c.quadraticCurveTo(tx, cy - w * .11, tx + half, cy + w * .02); c.closePath(); });
    }
  } else if (species === 'cactus') {
    const h = w * (.14 + .3 * t), bw = w * .14;
    fill('#16A34A', () => c.roundRect(base.x - bw / 2, base.y - h, bw, h + w * .01, bw / 2));
    line(base.x, base.y - h + bw * .4, base.x, base.y, '#15803D', w * .01);
    if (t > .35) {
      const a = Math.min(1, (t - .35) / .65);
      fill('#22C55E', () => c.roundRect(base.x - bw * 1.35, base.y - h * .62 - w * .1 * a, bw * .5, h * .24 + w * .1 * a, bw));
      fill('#22C55E', () => c.roundRect(base.x - bw * 1.35, base.y - h * .44, bw * .95, h * .08, bw));
      if (t > .55) {
        fill('#22C55E', () => c.roundRect(base.x + bw * .85, base.y - h * .8 - w * .06 * a, bw * .5, h * .25 + w * .06 * a, bw));
        fill('#22C55E', () => c.roundRect(base.x + bw * .4, base.y - h * .62, bw * .95, h * .08, bw));
      }
    }
    if (t > .8) { petals(base.x, base.y - h, 6, w * .06, w * .05, '#F472B6'); circle(base.x, base.y - h, w * .02, '#FBBF24'); }
  } else if (species === 'lavender') {
    const stems = 1 + Math.min(2, Math.floor(t * 3));
    for (let s = 0; s < stems; s++) {
      const dx = (s - (stems - 1) / 2) * w * .08, h = w * (.2 + .3 * t) * (s === 1 ? 1 : .85);
      const tx = base.x + dx * 1.6, ty = base.y - h;
      line(base.x + dx * .3, base.y, tx, ty, STEM, w * .02);
      if (t > .3) for (let i = 0, n = Math.ceil(6 * (t - .3) / .7); i < n; i++) {
        oval(tx + (base.x - tx) * i * .07 + (i % 2 ? w * .015 : -w * .015), ty + (base.y - ty) * i * .07, w * .045, w * .06, i < 2 ? '#C4B5FD' : '#8B5CF6');
      }
    }
    leaf(base.x, base.y - w * .04, -2.6, w * .1, LEAF_D); leaf(base.x, base.y - w * .04, -.5, w * .1, LEAF);
  } else {
    const h = w * (.16 + .34 * t), tx = base.x, ty = base.y - h;
    c.strokeStyle = STEM; c.lineWidth = w * .028; c.lineCap = 'round'; c.beginPath(); c.moveTo(base.x, base.y); c.quadraticCurveTo(base.x + w * .04, base.y - h * .5, tx, ty); c.stroke();
    const leaves = 1 + Math.min(3, Math.floor(t * 4));
    for (let i = 0; i < leaves; i++) { const f = .25 + i * .2; leaf(base.x + w * .02 * Math.sin(f * Math.PI), base.y - h * f, i % 2 ? -.6 : -2.5, w * (.08 + .05 * t), i % 2 ? LEAF_D : LEAF); }
    if (species === 'lotus') { leaf(base.x - w * .02, base.y - w * .01, -2.9, w * .14 * (.5 + t), LEAF_D); leaf(base.x + w * .02, base.y - w * .01, -.25, w * .14 * (.5 + t), LEAF); }
    if (t >= .45) {
      const b = Math.min(1, (t - .45) / .55);
      if (b < .35) {
        const r = w * (.035 + .05 * b / .35);
        oval(tx, ty - r * .4, r * 1.4, r * 2, {sunflower: '#FBBF24', daisy: '#fff', tulip: '#EF4444'}[species] || '#F472B6');
        leaf(tx, ty, -2.2, r * 1.2, LEAF_D); leaf(tx, ty, -.9, r * 1.2, LEAF_D);
      } else {
        const r = w * (.07 + .09 * b);
        if (species === 'sunflower') { petals(tx, ty, 14, r, r * .55, '#FBBF24'); circle(tx, ty, r * .5, '#7C4A1E'); }
        else if (species === 'daisy') { petals(tx, ty, 12, r, r * .45, '#fff'); circle(tx, ty, r * .38, '#FBBF24'); }
        else if (species === 'tulip') { oval(tx - r * .45, ty - r * .1, r * .9, r * 1.5, '#EF4444'); oval(tx + r * .45, ty - r * .1, r * .9, r * 1.5, '#EF4444'); oval(tx, ty - r * .25, r * .95, r * 1.6, '#F87171'); }
        else if (species === 'rose') { ['#F472B6', '#E25A9C', '#D03C82', '#BE185D'].forEach((col, i) => circle(tx, ty, r * (1 - i * .22), col)); c.strokeStyle = '#FBCFE8'; c.lineWidth = w * .012; c.beginPath(); c.arc(tx, ty, r * .45, 0, 4.2); c.stroke(); }
        else if (species === 'lotus') {
          for (let i = -2; i <= 2; i++) { c.save(); c.translate(tx, ty + r * .3); c.rotate(i * .42); fill(Math.abs(i) === 2 ? '#F9A8D4' : '#F472B6', () => { c.moveTo(0, 0); c.quadraticCurveTo(-r * .45, -r * .6, 0, -r * 1.35); c.quadraticCurveTo(r * .45, -r * .6, 0, 0); }); c.restore(); }
        }
      }
    }
  }
  if (g >= 1) {
    const col = dark ? '#FDE68A' : '#F59E0B';
    [[.18, .2, .035], [.82, .16, .028], [.86, .46, .022]].forEach(([x, y, s]) => {
      const ox = w * x, oy = w * y, r = w * s;
      fill(col, () => { c.moveTo(ox, oy - r); c.quadraticCurveTo(ox, oy, ox + r, oy); c.quadraticCurveTo(ox, oy, ox, oy + r); c.quadraticCurveTo(ox, oy, ox - r, oy); c.quadraticCurveTo(ox, oy, ox, oy - r); });
    });
  }
}
/** Draws every <canvas data-plant> on the page, growing from its previous stage. */
function paintPlants(root = document) {
  root.querySelectorAll('canvas[data-plant]').forEach(cv => {
    const species = cv.dataset.plant, to = +cv.dataset.g, from = +(cv.dataset.from ?? 0);
    const t0 = performance.now(), dur = 900;
    const step = now => {
      const k = Math.min(1, (now - t0) / dur), e = 1 + 2.7 * Math.pow(k - 1, 3) + 1.7 * Math.pow(k - 1, 2); // easeOutBack
      drawPlant(cv, species, Math.max(0, Math.min(1, from + (to - from) * e)));
      if (k < 1) requestAnimationFrame(step);
    };
    requestAnimationFrame(step);
  });
}
const plantCanvas = (g, size, from = 0) => `<canvas data-plant="${plantOf(g.id)}" data-g="${goalProgress(g)}" data-from="${from}" style="width:${size}px;height:${size}px" width="${size}"></canvas>`;

/** Detail sheets: Close + Delete (tap twice), no Save. */
function bindDetail(onDelete) {
  $('mCancel').onclick = closeModal;
  const b = $('mDel');
  b.onclick = () => {
    if (b.dataset.armed) { onDelete(); return; }
    b.dataset.armed = '1'; b.textContent = L('tapAgain');
    setTimeout(() => { delete b.dataset.armed; b.textContent = L('delete'); }, 3000);
  };
}

/* ---------- screens ---------- */
const freqLabel = f => L('rec.' + f);
function renderRecurring(v) {
  const list = S.recurring;
  const perMonth = list.filter(r => r.type === 'expense').reduce((s, r) => s + (r.freq === 'weekly' ? r.amount * 52 / 12 : r.freq === 'yearly' ? r.amount / 12 : r.amount), 0);
  v.innerHTML = `
  <div class="actions" style="margin:0 0 12px"><button class="btn pri" id="rAdd">＋ ${L('rec.add')}</button></div>
  ${list.length ? `<div class="muted" style="margin:0 4px 10px;font-weight:600">${L('rec.perMonth', {x: fmtShort(Math.round(perMonth))})}</div>
  <div class="card" style="padding:4px 14px">${list.map(r => { const ct = catOf(r.categoryId);
    return `<div class="tx" data-rec="${esc(r.id)}"><div class="ico" style="background:${safeColor(ct.color)}1f">${esc(ct.icon)}</div>
      <div class="mid"><div class="name">${esc(r.note || ct.name)}</div><div class="sub">${freqLabel(r.freq)} · ${L('rec.next', {d: fmtDate(nextOccurrence(r))})}${r.auto ? ' · ' + L('rec.auto') : ''}</div></div>
      <div class="amt ${r.type === 'income' ? 'inc' : ''}">${r.type === 'income' ? '+' : '−'}${fmt(r.amount)}</div></div>`; }).join('')}</div>`
  : `<div class="card">${emptyState('🔁', L('rec.empty'))}</div>`}`;
  $('rAdd').onclick = () => openRecForm();
  v.querySelectorAll('[data-rec]').forEach(el => el.onclick = () => openRecForm(S.recurring.find(r => r.id === el.dataset.rec)));
}
function openRecForm(r) {
  const s = {type: r ? r.type : 'expense', cat: r ? r.categoryId : '', freq: r ? r.freq : 'monthly'};
  openModal(`<h3>${L(r ? 'rec.edit' : 'rec.add')}</h3>
    <div class="seg" id="rType">${['expense', 'income'].map(k => `<button type="button" data-type="${k}">${L(k)}</button>`).join('')}</div>
    <label class="f">${L('tx.amount', {c: CURRENCY})}</label><input id="rAmt" class="money" inputmode="numeric" placeholder="0" value="${moneyStr(r ? r.amount : 0)}">
    <label class="f">${L('tx.category')}</label><div class="catgrid" id="rCats"></div>
    <label class="f">${L('rec.freq')}</label><div class="seg" id="rFreq">${['weekly', 'monthly', 'yearly'].map(k => `<button type="button" data-f="${k}">${freqLabel(k)}</button>`).join('')}</div>
    <label class="f">${L('rec.start')}</label><input id="rStart" type="date" value="${r ? r.startDate : today()}">
    <label class="f">${L('tx.note')}</label><input id="rNote" maxlength="200" placeholder="${L('tx.optional')}" value="${esc(r ? r.note : '')}">
    <label class="switch-row" style="margin-top:12px"><span>${L('rec.auto')}<small>${L('rec.autoHint')}</small></span><input type="checkbox" id="rAuto" ${r && r.auto ? 'checked' : ''}></label>
    ${actionsHtml(!!r)}`);
  bindMoney($('rAmt'));
  const paint = () => {
    $('rType').querySelectorAll('button').forEach(b => b.classList.toggle('on', b.dataset.type === s.type));
    $('rFreq').querySelectorAll('button').forEach(b => b.classList.toggle('on', b.dataset.f === s.freq));
    const cats = live('categories').filter(c => c.type === s.type);
    if (!cats.some(c => c.id === s.cat)) s.cat = cats[0] ? cats[0].id : '';
    $('rCats').innerHTML = cats.map(c => `<button type="button" data-pick="${esc(c.id)}" class="${c.id === s.cat ? 'on' : ''}"><span>${esc(c.icon)}</span>${esc(seedName(c))}</button>`).join('');
  };
  $('rType').onclick = e => { const b = e.target.closest('[data-type]'); if (b) { s.type = b.dataset.type; paint(); } };
  $('rFreq').onclick = e => { const b = e.target.closest('[data-f]'); if (b) { s.freq = b.dataset.f; paint(); } };
  $('rCats').onclick = e => { const b = e.target.closest('[data-pick]'); if (b) { s.cat = b.dataset.pick; paint(); } };
  paint();
  bindActions(() => {
    const amount = parseMoney($('rAmt').value);
    if (!(amount > 0)) return toast(L('tx.needAmount'), 'err');
    const rec = {id: r ? r.id : newId('rc'), type: s.type, amount, categoryId: s.cat, walletId: defaultWalletId(), note: $('rNote').value.trim(), freq: s.freq, startDate: $('rStart').value || today(), auto: $('rAuto').checked};
    S.recurring = [rec, ...S.recurring.filter(x => x.id !== rec.id)];
    closeModal(); persist(); render(); toast(L('rec.saved'));
  }, r && (() => { const old = r; S.recurring = S.recurring.filter(x => x.id !== r.id); closeModal(); persist(); render();
    toast(L('rec.deleted'), null, {label: L('undo'), fn: () => { S.recurring.push(old); persist(); render(); }}); }));
}

function renderDebts(v) {
  const list = debtView === 'open' ? openDebts() : S.debts.filter(d => debtLeft(d) === 0);
  const owed = openDebts().filter(d => d.kind === 'lent').reduce((s, d) => s + debtLeft(d), 0);
  const owe = openDebts().filter(d => d.kind === 'borrowed').reduce((s, d) => s + debtLeft(d), 0);
  v.innerHTML = `
  <div class="tiles"><div class="tile in"><div class="muted">${L('debt.owedToMe')}</div><div class="v inc">${fmt(owed)}</div></div>
    <div class="tile out"><div class="muted">${L('debt.iOwe')}</div><div class="v exp">${fmt(owe)}</div></div></div>
  ${segHtml('dSeg', [['open', L('debt.open')], ['settled', L('debt.settled')]], debtView, 'dv')}
  <div class="actions" style="margin:0 0 12px"><button class="btn pri" id="dAdd">＋ ${L('debt.add')}</button></div>
  ${list.length ? `<div class="card" style="padding:4px 14px">${list.map(d => { const lent = d.kind === 'lent', over = debtLeft(d) > 0 && d.dueDate && d.dueDate < today();
    const sub = [L(lent ? 'debt.lent' : 'debt.borrowed'), fmtDate(d.date), over ? L('debt.overdue') : (d.dueDate && debtLeft(d) ? L('debt.due') + ' ' + fmtDate(d.dueDate) : '')].filter(Boolean).join(' · ');
    return `<div class="tx" data-debt="${esc(d.id)}"><span class="av" style="width:40px;height:40px;font-size:17px;background:${lent ? 'var(--inc)' : 'var(--exp)'}">${esc(d.person.charAt(0).toUpperCase())}</span>
      <div class="mid"><div class="name">${esc(d.person)}</div><div class="sub" style="${over ? 'color:var(--exp)' : ''}">${esc(sub)}</div>
      ${debtPaid(d) && debtLeft(d) ? progress(debtPaid(d), d.amount, lent ? 'var(--inc)' : 'var(--exp)') : ''}</div>
      <div class="amt ${lent ? 'inc' : 'exp'}">${fmt(debtLeft(d) || d.amount)}</div></div>`; }).join('')}</div>`
  : `<div class="card">${emptyState('🤝', L('debt.empty'))}</div>`}`;
  $('dSeg').onclick = e => { const b = e.target.closest('[data-dv]'); if (b) { debtView = b.dataset.dv; render(); } };
  $('dAdd').onclick = () => openDebtForm();
  v.querySelectorAll('[data-debt]').forEach(el => el.onclick = () => openDebtDetail(el.dataset.debt));
}
function openDebtDetail(id) {
  const d = S.debts.find(x => x.id === id); if (!d) return;
  const lent = d.kind === 'lent';
  openModal(`<h3>${L(lent ? 'debt.lentTo' : 'debt.borrowedFrom', {n: esc(d.person)})}</h3>
    <div class="amt-big" style="text-align:left;color:${lent ? 'var(--inc)' : 'var(--exp)'}">${debtLeft(d) ? L('debt.left', {x: fmt(debtLeft(d))}) : L('debt.settled')}</div>
    <div class="muted" style="margin:4px 0 10px">${L('debt.paidOf', {p: fmt(debtPaid(d)), t: fmt(d.amount)})}</div>
    ${progress(debtPaid(d), d.amount, lent ? 'var(--inc)' : 'var(--exp)')}
    ${debtLeft(d) ? `<label class="f">${L('debt.record')}</label><input id="pAmt" class="money" inputmode="numeric" placeholder="0">
      <div class="actions"><button class="btn" id="pAll">${L('debt.paidAll')}</button><button class="btn pri" id="pSave">${L('save')}</button></div>` : ''}
    ${d.payments.length ? `<label class="f">${L('debt.payments')}</label>${d.payments.slice().reverse().map(p => `<div class="row" style="padding:6px 0"><span class="muted">${fmtDate(p.date)}</span><b>${fmt(p.amount)}</b></div>`).join('')}` : ''}
    <div class="actions"><button class="btn danger" id="mDel">${L('delete')}</button><button class="btn" id="mCancel">${L('close')}</button></div>`);
  const pay = amt => {
    if (!(amt > 0)) return toast(L('tx.needAmount'), 'err');
    d.payments.push({date: today(), amount: Math.min(amt, debtLeft(d))}); persist(); render(); openDebtDetail(id);
    toast(L('debt.paymentSaved'), null, {label: L('undo'), fn: () => { d.payments.pop(); persist(); render(); }});
  };
  if ($('pAmt')) { bindMoney($('pAmt')); $('pSave').onclick = () => pay(parseMoney($('pAmt').value)); $('pAll').onclick = () => pay(debtLeft(d)); }
  bindDetail(() => { S.debts = S.debts.filter(x => x.id !== id); closeModal(); persist(); render();
    toast(L('debt.deleted'), null, {label: L('undo'), fn: () => { S.debts.push(d); persist(); render(); }}); });
}
function openDebtForm() {
  let kind = 'lent';
  openModal(`<h3>${L('debt.add')}</h3>
    <div class="seg" id="dKind"><button type="button" data-k="lent">${L('debt.lent')}</button><button type="button" data-k="borrowed">${L('debt.borrowed')}</button></div>
    <label class="f">${L('debt.person')}</label><input id="dPerson" maxlength="60" placeholder="${L('debt.personPh')}">
    <label class="f">${L('tx.amount', {c: CURRENCY})}</label><input id="dAmt" class="money" inputmode="numeric" placeholder="0">
    <label class="f">${L('debt.due')}</label><input id="dDue" type="date">
    <label class="f">${L('tx.note')}</label><input id="dNote" maxlength="200" placeholder="${L('tx.optional')}">
    ${actionsHtml(false)}`);
  bindMoney($('dAmt'));
  const paint = () => $('dKind').querySelectorAll('button').forEach(b => b.classList.toggle('on', b.dataset.k === kind));
  $('dKind').onclick = e => { const b = e.target.closest('[data-k]'); if (b) { kind = b.dataset.k; paint(); } };
  paint();
  bindActions(() => {
    const person = $('dPerson').value.trim(), amount = parseMoney($('dAmt').value);
    if (!person) return toast(L('debt.needPerson'), 'err');
    if (!(amount > 0)) return toast(L('tx.needAmount'), 'err');
    S.debts.unshift({id: newId('d'), person, kind, amount, date: today(), dueDate: $('dDue').value, note: $('dNote').value.trim(), payments: []});
    closeModal(); persist(); render(); toast(L('debt.saved'));
  });
}

function renderGoals(v) {
  const total = S.goals.reduce((s, g) => s + goalSaved(g), 0);
  v.innerHTML = `
  <div class="actions" style="margin:0 0 12px"><button class="btn pri" id="gAddGoal">＋ ${L('goal.add')}</button></div>
  ${S.goals.length ? `<div class="muted" style="margin:0 4px 10px;font-weight:600">${L('goal.total', {x: fmt(total)})}</div>` + S.goals.map(g => {
    const p = goalProgress(g), done = p >= 1;
    return `<div class="card goal" data-goal="${esc(g.id)}"><div class="row" style="gap:12px;justify-content:flex-start">${plantCanvas(g, 64)}
      <div class="mid" style="flex:1"><b>${esc(g.icon)} ${esc(g.name)}</b><div class="muted" style="font-size:12.5px">${L('goal.savedOf', {s: fmtShort(goalSaved(g)), t: fmtShort(g.target)})}</div></div>
      <b style="color:${done ? 'var(--inc)' : 'var(--pri)'}">${Math.round(p * 100)}%</b></div>
      ${progress(goalSaved(g), g.target, done ? 'var(--inc)' : 'var(--pri)')}
      ${done ? `<div class="muted" style="font-size:12.5px;margin-top:6px">🎉 ${L('goal.reached')}</div>` : g.deadline ? `<div class="muted" style="font-size:12.5px;margin-top:6px">${L('goal.perMonth', {x: fmtShort(goalPerMonth(g)), d: monthName(g.deadline.slice(0, 7))})}</div>` : ''}</div>`; }).join('')
  : `<div class="card">${emptyState('🌱', L('goal.empty'))}</div>`}`;
  $('gAddGoal').onclick = () => openGoalForm();
  v.querySelectorAll('[data-goal]').forEach(el => el.onclick = () => openGoalDetail(el.dataset.goal));
  paintPlants(v);
}
function openGoalDetail(id, from) {
  const g = S.goals.find(x => x.id === id); if (!g) return;
  const done = goalProgress(g) >= 1;
  openModal(`<div style="display:flex;justify-content:center">${plantCanvas(g, 190, from ?? 0)}</div>
    <div class="muted" style="text-align:center;font-size:12.5px;margin-bottom:10px">${L('goal.grows', {p: L('plant.' + plantOf(g.id))})}</div>
    <h3>${esc(g.icon)} ${esc(g.name)}</h3>
    <div class="amt-big" style="text-align:left;font-size:22px;color:${done ? 'var(--inc)' : 'inherit'}">${L('goal.savedOf', {s: fmt(goalSaved(g)), t: fmt(g.target)})}</div>
    ${progress(goalSaved(g), g.target, done ? 'var(--inc)' : 'var(--pri)')}
    ${!done && g.deadline ? `<div class="muted" style="font-size:12.5px;margin-top:6px">${L('goal.perMonth', {x: fmtShort(goalPerMonth(g)), d: monthName(g.deadline.slice(0, 7))})}</div>` : ''}
    <label class="f">${L('goal.deposit')}</label>
    <div class="chips-row">${[100000, 500000, 1000000, 2000000].map(v => `<button class="btn sm" data-dep="${v}">+${v >= 1e6 ? v / 1e6 + (lang() === 'vi' ? 'tr' : 'M') : v / 1000 + 'k'}</button>`).join('')}</div>
    <div class="actions"><button class="btn danger" id="mDel">${L('delete')}</button><button class="btn" id="mCancel">${L('close')}</button></div>`);
  paintPlants($('modalBody'));
  $('modalBody').querySelectorAll('[data-dep]').forEach(b => b.onclick = () => {
    const before = goalProgress(g), amt = +b.dataset.dep;
    g.deposits.push({date: today(), amount: amt}); persist(); render(); openGoalDetail(id, before);
    toast(L('goal.added', {x: fmtShort(amt), n: g.name}), null, {label: L('undo'), fn: () => { g.deposits.pop(); persist(); render(); }});
  });
  bindDetail(() => { S.goals = S.goals.filter(x => x.id !== id); closeModal(); persist(); render();
    toast(L('goal.deleted'), null, {label: L('undo'), fn: () => { S.goals.push(g); persist(); render(); }}); });
}
function openGoalForm() {
  const icons = ['🎯', '🏍️', '🚗', '🏠', '✈️', '📱', '💻', '💍', '🎓', '🎁'];
  let icon = '🎯';
  openModal(`<h3>${L('goal.add')}</h3>
    <div class="emojis" id="gIcons">${icons.map(e => `<button type="button">${e}</button>`).join('')}</div>
    <label class="f">${L('goal.name')}</label><input id="gName" maxlength="60" placeholder="${L('goal.namePh')}">
    <label class="f">${L('goal.target')}</label><input id="gTarget" class="money" inputmode="numeric" placeholder="0">
    <label class="f">${L('goal.deadline')}</label><input id="gDeadline" type="date">
    ${actionsHtml(false)}`);
  bindMoney($('gTarget'));
  $('gIcons').onclick = e => { const b = e.target.closest('button'); if (b) { icon = b.textContent; $('gIcons').querySelectorAll('button').forEach(x => x.classList.toggle('on', x === b)); } };
  bindActions(() => {
    const name = $('gName').value.trim(), target = parseMoney($('gTarget').value);
    if (!name) return toast(L('goal.needName'), 'err');
    if (!(target > 0)) return toast(L('tx.needAmount'), 'err');
    S.goals.unshift({id: newId('g'), name, icon, target, deadline: $('gDeadline').value, deposits: []});
    closeModal(); persist(); render(); toast(L('goal.saved'));
  });
}
