/* =====================================================================
   Demo mode
   Active when the app is served under /demo/ (GitHub Pages) or opened with ?demo.
   - Uses its own IndexedDB database, so it never touches real data.
   - Fills about three months of realistic sample transactions on first open.
   Also used by scripts/screenshots.mjs to render the README screenshots.
   ===================================================================== */
(function (root) {
  'use strict';
  const active = /\/demo(\/|$)/.test(root.location.pathname) || new URLSearchParams(root.location.search).has('demo');

  /** Adds sample wallets, transactions and budgets. `app` = {S, upsert, stamp}. Dates are relative to today. */
  function seed(app) {
    const {S, upsert, stamp} = app;
    const pad = n => String(n).padStart(2, '0');
    const now = new Date();
    const day = n => { const d = new Date(now); d.setDate(d.getDate() - n); return d.getFullYear() + '-' + pad(d.getMonth() + 1) + '-' + pad(d.getDate()); };
    if (!S.wallets.some(w => w.id === 'w_momo')) S.wallets.push({id: 'w_momo', name: 'MoMo', initial: 5000000, icon: '📱', updatedAt: 1, deleted: 0});
    S.wallets.forEach(w => { if (w.id === 'w_cash') w.initial = 6000000; if (w.id === 'w_bank') w.initial = 42000000; });
    const add = (n, type, categoryId, amount, walletId, note, toWalletId = '') =>
      upsert('transactions', {type, amount, categoryId, walletId, toWalletId, date: day(n), note, createdAt: stamp()}, 't');

    for (const m of [0, 30, 60]) {
      add(m, 'income', 'c_salary', 28000000, 'w_bank', 'Salary');
      if (m) add(m + 5, 'income', 'c_bonus', 3000000, 'w_bank', 'Project bonus');
      add(m + 1, 'expense', 'c_housing', 7500000, 'w_bank', 'Rent');
      add(m + 3, 'expense', 'c_bills', 1250000, 'w_bank', 'Electricity & water');
      add(m + 4, 'expense', 'c_bills', 250000, 'w_momo', 'Internet');
      add(m + 8, 'expense', 'c_shopping', m ? 1890000 : 1450000, 'w_bank', 'Shopee');
      add(m + 12, 'expense', 'c_entertainment', 360000, 'w_momo', 'Movies');
      add(m + 15, 'expense', 'c_health', 420000, 'w_cash', 'Pharmacy');
      add(m + 18, 'expense', 'c_family', 2000000, 'w_bank', 'Parents');
    }
    const meals = [['Phở', 45000], ['Coffee', 35000], ['Lunch', 65000], ['Bún chả', 50000], ['Milk tea', 55000], ['Dinner', 180000]];
    for (let n = 0; n < 60; n++) {
      const [note, amount] = meals[n % meals.length];
      add(n, 'expense', 'c_food', amount, n % 3 ? 'w_cash' : 'w_momo', note);
      if (n % 4 === 1) add(n, 'expense', 'c_transport', n % 8 === 1 ? 90000 : 32000, 'w_momo', n % 8 === 1 ? 'Fuel' : 'Grab');
    }
    add(2, 'transfer', '', 2000000, 'w_bank', '', 'w_cash');
    [['c_food', 4000000], ['c_transport', 1000000], ['c_shopping', 1500000], ['c_entertainment', 1000000]]
      .forEach(([categoryId, limit]) => upsert('budgets', {categoryId, limit}, 'b'));
    S.inbox.unshift({id: 'demo_inbox', type: 'expense', amount: 250000, note: 'GRAB*FOOD 0123', date: day(0),
      categoryId: 'c_food', walletId: 'w_bank', source: 'demo', time: Date.now(),
      raw: 'TK 1234xxx -250,000VND luc 12:05. SD: 92,270,000VND. ND: GRAB*FOOD 0123'});
    S.demoSeeded = true;
  }

  /** Sample groups with made-up friends (the real app keeps groups in Firestore). Splits follow groups.js rules. */
  function seedGroups(S) {
    const pad = n => String(n).padStart(2, '0');
    const day = n => { const d = new Date(); d.setDate(d.getDate() - n); return d.getFullYear() + '-' + pad(d.getMonth() + 1) + '-' + pad(d.getDate()); };
    const eq = (amount, people) => { const b = Math.floor(amount / people.length), r = amount % people.length;
      return Object.fromEntries(people.map((u, i) => [u, b + (i < r ? 1 : 0)])); };
    const all = ['me', 'u_minh', 'u_lan', 'u_huy'];
    S.groups = [{
      id: 'g_dalat', name: 'Đà Lạt 3N2Đ', icon: '🏕️', inviteCode: 'K7P2QX', ownerUid: 'me',
      members: [{uid: 'me', name: 'You'}, {uid: 'u_minh', name: 'Minh'}, {uid: 'u_lan', name: 'Lan'}, {uid: 'u_huy', name: 'Huy'}],
      expenses: [
        {id: 'e1', title: 'Homestay', amount: 2400000, paidBy: 'me', split: eq(2400000, all), mode: 'equal', date: day(9)},
        {id: 'e2', title: 'Lẩu gà lá é', amount: 1200000, paidBy: 'u_minh', split: eq(1200000, all), mode: 'equal', date: day(9)},
        {id: 'e3', title: 'Xăng + gửi xe', amount: 480000, paidBy: 'u_huy', split: {me: 240000, u_huy: 240000}, mode: 'equal', date: day(8)},
        {id: 'e4', title: 'Cà phê Túi Mơ To', amount: 260000, paidBy: 'u_lan', split: {me: 70000, u_minh: 60000, u_lan: 65000, u_huy: 65000}, mode: 'exact', date: day(8)},
        {id: 'e5', title: 'Vé tham quan', amount: 600000, paidBy: 'me', split: {me: 300000, u_lan: 150000, u_minh: 150000}, mode: 'shares', date: day(7)}
      ],
      settlements: [{id: 's1', from: 'u_huy', to: 'me', amount: 300000, date: day(5)}]
    }, {
      id: 'g_room', name: 'Phòng trọ 302', icon: '🏠', inviteCode: 'M4TR9B', ownerUid: 'u_lan',
      members: [{uid: 'u_lan', name: 'Lan'}, {uid: 'me', name: 'You'}],
      expenses: [
        {id: 'e6', title: 'Điện nước', amount: 1250000, paidBy: 'me', split: eq(1250000, ['me', 'u_lan']), mode: 'equal', date: day(3)},
        {id: 'e7', title: 'Internet', amount: 250000, paidBy: 'u_lan', split: eq(250000, ['me', 'u_lan']), mode: 'equal', date: day(4)}
      ],
      settlements: []
    }];
    S.groupsSeeded = true;
  }

  root.PFDemo = {active, dbName: active ? 'personal-finance-demo' : 'personal-finance', seed, seedGroups};
})(typeof window !== 'undefined' ? window : globalThis);
