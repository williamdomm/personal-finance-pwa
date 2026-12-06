/* =====================================================================
   Groups & split bills – web demo version of the v2 feature (FR-100/101).
   In the Android app groups live in Firestore and every change goes through the
   `groups` Cloud Function. The demo keeps them in S.groups (this browser only),
   with sample friends, but uses the same split and balance rules
   (apps/mobile/lib/domain/use_cases/group_balances.dart).
   Loaded before app.js; uses its helpers (L, esc, fmt, openModal…) at call time.
   ===================================================================== */
'use strict';

const ME = 'me';
let curGroupId = '';
let grpMode = 'equal';

/* ---------- pure rules (same as the app and the backend) ---------- */
function grpSplit(total, mode, people, weights) {
  if (!(total > 0) || !people.length) return null;
  if (mode === 'equal') {
    const base = Math.floor(total / people.length), rest = total % people.length;
    return Object.fromEntries(people.map((u, i) => [u, base + (i < rest ? 1 : 0)]));
  }
  if (mode === 'exact') {
    const parts = people.map(u => [u, weights[u] || 0]);
    if (parts.some(([, v]) => v < 0) || parts.reduce((s, [, v]) => s + v, 0) !== total) return null;
    return Object.fromEntries(parts.filter(([, v]) => v > 0));
  }
  const w = Object.fromEntries(people.map(u => [u, weights[u] ?? 1]));
  if (Object.values(w).some(v => !(v >= 1 && v <= 1000))) return null;
  const sum = Object.values(w).reduce((a, b) => a + b, 0);
  const raw = Object.fromEntries(people.map(u => [u, total * w[u] / sum]));
  const out = Object.fromEntries(people.map(u => [u, Math.floor(raw[u])]));
  let left = total - Object.values(out).reduce((a, b) => a + b, 0);
  const order = [...people].sort((a, b) => (raw[b] - out[b]) - (raw[a] - out[a]) || people.indexOf(a) - people.indexOf(b));
  for (const u of order) { if (!left) break; out[u]++; left--; }
  return Object.fromEntries(Object.entries(out).filter(([, v]) => v > 0));
}
function grpNet(g) {
  const net = Object.fromEntries(g.members.map(m => [m.uid, 0]));
  const add = (u, v) => net[u] = (net[u] || 0) + v;
  g.expenses.filter(e => !e.deleted).forEach(e => { add(e.paidBy, e.amount); Object.entries(e.split).forEach(([u, p]) => add(u, -p)); });
  g.settlements.forEach(s => { add(s.from, s.amount); add(s.to, -s.amount); });
  return net;
}
function grpPlan(net) {
  const deb = Object.entries(net).filter(([, v]) => v < 0).map(([u, v]) => [u, -v]);
  const cre = Object.entries(net).filter(([, v]) => v > 0).map(([u, v]) => [u, v]);
  const by = (a, b) => b[1] - a[1] || a[0].localeCompare(b[0]);
  const out = [];
  while (deb.length && cre.length) {
    deb.sort(by); cre.sort(by);
    const d = deb[0], c = cre[0], pay = Math.min(d[1], c[1]);
    out.push({from: d[0], to: c[0], amount: pay});
    d[1] -= pay; c[1] -= pay;
    if (!d[1]) deb.shift();
    if (!c[1]) cre.shift();
  }
  return out;
}

/* ---------- helpers ---------- */
const AV_COLORS = ['#5b4cf5', '#0ea5e9', '#10b981', '#f59e0b', '#ef4444', '#ec4899', '#8b5cf6', '#14b8a6'];
const grp = () => (S.groups || []).find(g => g.id === curGroupId);
const mName = (g, uid) => uid === ME ? L('grp.you') : ((g.members.find(m => m.uid === uid) || {}).name || '?');
function avatar(g, uid, size = 36) {
  const n = uid === ME ? (L('grp.you')) : mName(g, uid);
  let h = 0; for (const c of uid) h = (h * 31 + c.charCodeAt(0)) | 0;
  return `<span class="av" style="width:${size}px;height:${size}px;font-size:${Math.round(size * .42)}px;background:${AV_COLORS[Math.abs(h) % AV_COLORS.length]}">${esc(n.trim().charAt(0).toUpperCase())}</span>`;
}
function newCode() {
  const A = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  let c = ''; for (let i = 0; i < 6; i++) c += A[Math.floor(Math.random() * A.length)];
  return c;
}
function grpSave(msg) { persist(); render(); if (msg) toast(msg); }
function openGroup(id) { curGroupId = id; go('group'); }

/* ---------- screens ---------- */
function renderGroups(v) {
  const list = S.groups || [];
  v.innerHTML = `
  <div class="note">🧪 ${L('grp.demoNote')}</div>
  <div class="actions" style="margin:0 0 14px"><button class="btn ghost" id="gJoin">${L('grp.join')}</button><button class="btn pri" id="gCreate">${L('grp.create')}</button></div>
  ${list.length ? list.map(g => {
    const mine = grpNet(g)[ME] || 0;
    return `<button class="card grp-row" data-group="${esc(g.id)}">
      <span class="ico">${esc(g.icon || '👥')}</span>
      <span class="mid"><b>${esc(g.name)}</b><small>${L('grp.members', {n: g.members.length})}</small></span>
      <span class="bal ${mine > 0 ? 'inc' : mine < 0 ? 'exp' : ''}">${mine ? (mine > 0 ? '+' : '−') + fmtShort(Math.abs(mine)) : L('grp.settledShort')}</span>
    </button>`; }).join('') : `<div class="card">${emptyState('👥', L('grp.empty'))}</div>`}`;
  $('gCreate').onclick = openCreateGroup;
  $('gJoin').onclick = openJoinGroup;
  v.querySelectorAll('[data-group]').forEach(b => b.onclick = () => openGroup(b.dataset.group));
}

function renderGroup(v) {
  const g = grp();
  if (!g) { go('groups'); return; }
  const net = grpNet(g), mine = net[ME] || 0, plan = grpPlan(net);
  const exps = g.expenses.filter(e => !e.deleted).sort((a, b) => (b.date + b.id).localeCompare(a.date + a.id));
  const total = exps.reduce((s, e) => s + e.amount, 0), myShare = exps.reduce((s, e) => s + (e.split[ME] || 0), 0);
  v.innerHTML = `
  <div class="hero grp-hero">
    <div class="lbl">${L('grp.members', {n: g.members.length})}</div>
    <div class="amt-xl" style="font-size:23px;margin-bottom:6px">${mine > 0 ? L('grp.owed', {x: fmt(mine)}) : mine < 0 ? L('grp.owe', {x: fmt(-mine)}) : L('grp.settled')}</div>
    <div class="lbl">${L('grp.total', {x: fmt(total), y: fmt(myShare)})}</div>
    <div class="avs">${g.members.map(m => avatar(g, m.uid, 30)).join('')}</div>
  </div>
  <div class="actions" style="margin:0 0 4px"><button class="btn ghost" id="gInvite">👋 ${L('grp.invite')}</button><button class="btn pri" id="gAdd">＋ ${L('grp.addExpense')}</button></div>
  ${plan.length ? `<div class="sec"><h3>${L('grp.plan')}</h3></div>
  <div class="card" style="padding:4px 16px">${plan.map((t, i) => `<div class="tx">
    ${avatar(g, t.from)}
    <div class="mid"><div class="name">${L('grp.pays', {a: esc(mName(g, t.from)), b: esc(mName(g, t.to))})}</div>
      <div class="sub" style="color:${t.from === ME ? 'var(--exp)' : t.to === ME ? 'var(--inc)' : ''};font-weight:700">${fmt(t.amount)}</div></div>
    ${t.from === ME || t.to === ME ? `<button class="btn sm" data-plan="${i}">${L('grp.markPaid')}</button>` : ''}</div>`).join('')}</div>` : ''}
  <div class="sec"><h3>${L('grp.expenses')}</h3></div>
  <div class="card" style="padding:4px 16px">${exps.length ? exps.map(e => `<div class="tx" data-exp="${esc(e.id)}">
    ${avatar(g, e.paidBy)}
    <div class="mid"><div class="name">${esc(e.title)}</div><div class="sub">${fmtDate(e.date)} · ${L('grp.paidBy', {n: esc(mName(g, e.paidBy))})}</div></div>
    <div style="text-align:right"><div class="amt">${fmt(e.amount)}</div><div class="sub muted" style="font-size:12px">${e.split[ME] ? L('grp.yourShare', {x: fmtShort(e.split[ME])}) : L('grp.notInvolved')}</div></div>
  </div>`).join('') : emptyState('🧾', L('grp.noExpenses'))}</div>
  ${g.settlements.length ? `<div class="sec"><h3>${L('grp.payments')}</h3></div>
  <div class="card" style="padding:4px 16px">${[...g.settlements].reverse().map(s => `<div class="tx"><div class="ico" style="background:var(--card-2)">🤝</div>
    <div class="mid"><div class="name">${L('grp.paid', {a: esc(mName(g, s.from)), b: esc(mName(g, s.to))})}</div><div class="sub">${fmtDate(s.date)}</div></div>
    <div class="amt">${fmt(s.amount)}</div></div>`).join('')}</div>` : ''}
  <button class="btn block danger" id="gLeave" style="margin:18px 0 8px">${L('grp.leave')}</button>`;
  $('gInvite').onclick = () => openInvite(g);
  $('gAdd').onclick = () => openExpenseForm(g);
  $('gLeave').onclick = () => leaveGroup(g);
  v.querySelectorAll('[data-plan]').forEach(b => b.onclick = () => openSettleForm(g, plan[+b.dataset.plan]));
  v.querySelectorAll('[data-exp]').forEach(r => r.onclick = () => openExpenseDetail(g, g.expenses.find(e => e.id === r.dataset.exp)));
}

/* ---------- sheets ---------- */
function openCreateGroup() {
  openModal(`<h3>${L('grp.create')}</h3>
    <label class="f">${L('grp.name')}</label><input id="gName" maxlength="60" placeholder="${L('grp.namePh')}">
    <div class="actions"><button class="btn" id="mCancel">${L('cancel')}</button><button class="btn pri" id="mSave">${L('grp.create')}</button></div>`);
  $('gName').focus();
  bindActions(() => {
    const name = $('gName').value.trim();
    if (!name) return toast(L('grp.name'), 'err');
    const g = {id: newId('g'), name, icon: '👥', inviteCode: newCode(), ownerUid: ME, members: [{uid: ME, name: L('grp.you')}], expenses: [], settlements: []};
    (S.groups = S.groups || []).unshift(g);
    closeModal(); curGroupId = g.id; tab = 'group'; grpSave(L('grp.created'));
    setTimeout(() => openInvite(g), 300);
  });
}
function openJoinGroup() {
  openModal(`<h3>${L('grp.join')}</h3>
    <label class="f">${L('grp.code')}</label><input id="gCode" maxlength="8" placeholder="${L('grp.codePh')}" style="text-transform:uppercase;letter-spacing:4px;font-weight:800;text-align:center;font-size:22px">
    <div class="hint">${L('grp.joinDemo')}</div>
    <div class="actions"><button class="btn" id="mCancel">${L('cancel')}</button><button class="btn pri" id="mSave">${L('grp.join')}</button></div>`);
  $('gCode').focus();
  bindActions(() => {
    const code = $('gCode').value.toUpperCase().replace(/[^A-Z0-9]/g, '');
    if (code.length !== 6) return toast(L('grp.codePh'), 'err');
    const have = (S.groups || []).find(g => g.inviteCode === code);
    if (have) { closeModal(); openGroup(have.id); return; }
    const g = {id: newId('g'), name: 'Team ' + code.slice(0, 3), icon: '🏸', inviteCode: code, ownerUid: 'u_minh',
      members: [{uid: 'u_minh', name: 'Minh'}, {uid: 'u_lan', name: 'Lan'}, {uid: ME, name: L('grp.you')}], expenses: [], settlements: []};
    (S.groups = S.groups || []).unshift(g);
    closeModal(); curGroupId = g.id; tab = 'group'; grpSave(L('grp.joined'));
  });
}
function openInvite(g) {
  openModal(`<h3>${L('grp.invite')}</h3>
    <div class="muted" style="text-align:center">${L('grp.code')}</div>
    <div class="code">${esc(g.inviteCode)}</div>
    <div class="actions"><button class="btn" id="gCopy">📋 ${L('grp.copy')}</button><button class="btn pri" id="gShare">↗ ${L('grp.invite')}</button></div>`);
  const text = L('grp.inviteText', {n: g.name, c: g.inviteCode});
  $('gCopy').onclick = () => { navigator.clipboard && navigator.clipboard.writeText(g.inviteCode).catch(() => {}); toast(L('grp.copied')); };
  $('gShare').onclick = () => {
    if (navigator.share) navigator.share({text}).catch(() => {});
    else { navigator.clipboard && navigator.clipboard.writeText(text).catch(() => {}); toast(L('grp.copied')); }
  };
}
function openExpenseForm(g) {
  const st = {paidBy: ME, people: g.members.map(m => m.uid), weights: {}};
  grpMode = 'equal';
  openModal(`<h3>${L('grp.addExpense')}</h3>
    <label class="f">${L('grp.expTitle')}</label><input id="eTitle" maxlength="80" placeholder="${L('grp.expTitlePh')}">
    <label class="f">${L('grp.amount')}</label><input id="eAmt" class="money" inputmode="numeric" placeholder="0">
    <label class="f">${L('grp.payer')}</label><select id="ePayer">${g.members.map(m => `<option value="${esc(m.uid)}">${esc(mName(g, m.uid))}</option>`).join('')}</select>
    <label class="f">${L('grp.splitAmong')}</label>
    <div class="seg" id="eMode">${['equal', 'shares', 'exact'].map(k => `<button type="button" data-mode="${k}">${L('grp.mode.' + k)}</button>`).join('')}</div>
    <div id="ePeople" style="margin-top:8px"></div>
    <div class="hint" id="eLeft"></div>
    <label class="f">${L('tx.date')}</label><input id="eDate" type="date" value="${today()}">
    <div class="actions"><button class="btn" id="mCancel">${L('cancel')}</button><button class="btn pri" id="mSave">${L('save')}</button></div>`);
  bindMoney($('eAmt'));
  $('eTitle').focus();
  const total = () => parseMoney($('eAmt').value);
  const preview = () => grpSplit(total(), grpMode, st.people, st.weights);
  const paint = () => {
    $('eMode').querySelectorAll('button').forEach(b => b.classList.toggle('on', b.dataset.mode === grpMode));
    const pv = preview() || {};
    $('ePeople').innerHTML = g.members.map(m => {
      const on = st.people.includes(m.uid);
      const field = !on || grpMode === 'equal' ? `<b class="pv">${on && pv[m.uid] ? fmt(pv[m.uid]) : ''}</b>`
        : grpMode === 'shares' ? `<input class="w" data-w="${esc(m.uid)}" inputmode="numeric" value="${st.weights[m.uid] ?? 1}" title="${L('grp.sharesHint')}"><b class="pv">${pv[m.uid] ? fmt(pv[m.uid]) : ''}</b>`
        : `<input class="w wide" data-w="${esc(m.uid)}" inputmode="numeric" placeholder="0" value="${st.weights[m.uid] ? Number(st.weights[m.uid]).toLocaleString(numLocale()) : ''}">`;
      return `<div class="person"><label><input type="checkbox" data-p="${esc(m.uid)}" ${on ? 'checked' : ''}> ${avatar(g, m.uid, 28)} ${esc(mName(g, m.uid))}</label>${field}</div>`;
    }).join('');
    let left = '';
    if (grpMode === 'exact') {
      const d = total() - st.people.reduce((s, u) => s + (st.weights[u] || 0), 0);
      left = d > 0 ? L('grp.exactLeft', {x: fmt(d)}) : d < 0 ? L('grp.exactOver', {x: fmt(-d)}) : '';
    } else if (grpMode === 'shares') left = L('grp.sharesHint');
    $('eLeft').textContent = left;
  };
  const refreshPv = () => {   // update amounts without re-rendering the inputs (keeps focus)
    const pv = preview() || {};
    $('ePeople').querySelectorAll('.person').forEach((row, i) => { const b = row.querySelector('.pv'); if (b) b.textContent = pv[g.members[i].uid] ? fmt(pv[g.members[i].uid]) : ''; });
    if (grpMode === 'exact') {
      const d = total() - st.people.reduce((s, u) => s + (st.weights[u] || 0), 0);
      $('eLeft').textContent = d > 0 ? L('grp.exactLeft', {x: fmt(d)}) : d < 0 ? L('grp.exactOver', {x: fmt(-d)}) : '';
    }
  };
  $('eAmt').addEventListener('input', refreshPv);
  $('ePayer').onchange = e => st.paidBy = e.target.value;
  $('eMode').onclick = e => { const b = e.target.closest('[data-mode]'); if (b) { grpMode = b.dataset.mode; st.weights = {}; paint(); } };
  $('ePeople').addEventListener('change', e => {
    const p = e.target.dataset.p; if (!p) return;
    st.people = e.target.checked ? g.members.map(m => m.uid).filter(u => u === p || st.people.includes(u)) : st.people.filter(u => u !== p);
    paint();
  });
  $('ePeople').addEventListener('input', e => {
    const u = e.target.dataset.w; if (!u) return;
    const n = Number(e.target.value.replace(/\D/g, '') || 0);
    if (grpMode === 'exact') e.target.value = n ? n.toLocaleString(numLocale()) : '';
    st.weights[u] = n; refreshPv();
  });
  paint();
  bindActions(() => {
    const title = $('eTitle').value.trim(), amount = total();
    if (!title) return toast(L('grp.needTitle'), 'err');
    if (!(amount > 0)) return toast(L('grp.needAmount'), 'err');
    if (!st.people.length) return toast(L('grp.needPeople'), 'err');
    const split = preview();
    if (!split) return toast(L('grp.badSplit'), 'err');
    g.expenses.push({id: newId('e'), title, amount, paidBy: st.paidBy, split, mode: grpMode, date: $('eDate').value || today(), createdBy: ME});
    closeModal(); grpSave(L('grp.saved'));
  });
}
function openExpenseDetail(g, e) {
  if (!e) return;
  openModal(`<h3>${esc(e.title)}</h3>
    <div class="amt-big">${fmt(e.amount)}</div>
    <div class="muted" style="text-align:center;margin-bottom:10px">${fmtDayLong(e.date)} · ${L('grp.paidBy', {n: esc(mName(g, e.paidBy))})}</div>
    <label class="f">${L('grp.splitDetail')} · ${L('grp.mode.' + (e.mode || 'equal'))}</label>
    <div class="card" style="padding:4px 14px;box-shadow:none;background:var(--card-2)">${Object.entries(e.split).map(([u, p]) =>
      `<div class="tx">${avatar(g, u, 30)}<div class="mid"><div class="name">${esc(mName(g, u))}</div></div><div class="amt">${fmt(p)}</div></div>`).join('')}</div>
    <div class="actions"><button class="btn danger" id="mDel">${L('delete')}</button><button class="btn" id="mCancel">${L('close')}</button></div>`);
  $('mCancel').onclick = closeModal;
  const b = $('mDel');
  b.onclick = () => {
    if (!b.dataset.armed) { b.dataset.armed = '1'; b.textContent = L('tapAgain'); return; }
    e.deleted = 1; closeModal(); grpSave(L('grp.deleted'));
  };
}
function openSettleForm(g, t) {
  const opts = sel => g.members.map(m => `<option value="${esc(m.uid)}" ${m.uid === sel ? 'selected' : ''}>${esc(mName(g, m.uid))}</option>`).join('');
  openModal(`<h3>${L('grp.settleTitle')}</h3>
    <label class="f">${L('grp.from')}</label><select id="sFrom">${opts(t.from)}</select>
    <label class="f">${L('grp.to')}</label><select id="sTo">${opts(t.to)}</select>
    <label class="f">${L('grp.amount')}</label><input id="sAmt" class="money" inputmode="numeric" value="${moneyStr(t.amount)}">
    <div class="actions"><button class="btn" id="mCancel">${L('cancel')}</button><button class="btn pri" id="mSave">${L('grp.markPaid')}</button></div>`);
  bindMoney($('sAmt'));
  bindActions(() => {
    const from = $('sFrom').value, to = $('sTo').value, amount = parseMoney($('sAmt').value);
    if (from === to) return toast(L('tx.sameWallet'), 'err');
    if (!(amount > 0)) return toast(L('grp.needAmount'), 'err');
    g.settlements.push({id: newId('s'), from, to, amount, date: today()});
    closeModal(); grpSave(L('grp.settledToast'));
  });
}
function leaveGroup(g) {
  if (grpNet(g)[ME]) return toast(L('grp.leaveOwe'), 'err');
  const b = $('gLeave');
  if (!b.dataset.armed) { b.dataset.armed = '1'; b.textContent = L('grp.leaveConfirm'); return; }
  S.groups = S.groups.filter(x => x.id !== g.id);
  curGroupId = ''; tab = 'groups'; grpSave(L('grp.left'));
}
