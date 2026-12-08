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
    const meals = [['Breakfast', 45000], ['Coffee', 35000], ['Lunch', 65000], ['Sandwich', 50000], ['Milk tea', 55000], ['Dinner', 180000]];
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
      raw: 'Account 1234xxx: -250,000 VND at 12:05. Balance 92,270,000 VND. Content: GRAB*FOOD 0123'});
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
      id: 'g_dalat', name: 'Da Lat weekend', icon: '🏕️', inviteCode: 'K7P2QX', ownerUid: 'me',
      members: [{uid: 'me', name: 'You'}, {uid: 'u_minh', name: 'Mike'}, {uid: 'u_lan', name: 'Lucy'}, {uid: 'u_huy', name: 'Henry'}],
      expenses: [
        {id: 'e1', title: 'Homestay', amount: 2400000, paidBy: 'me', split: eq(2400000, all), mode: 'equal', date: day(9)},
        {id: 'e2', title: 'Hotpot dinner', amount: 1200000, paidBy: 'u_minh', split: eq(1200000, all), mode: 'equal', date: day(9)},
        {id: 'e3', title: 'Fuel & parking', amount: 480000, paidBy: 'u_huy', split: {me: 240000, u_huy: 240000}, mode: 'equal', date: day(8)},
        {id: 'e4', title: 'Coffee on the hill', amount: 260000, paidBy: 'u_lan', split: {me: 70000, u_minh: 60000, u_lan: 65000, u_huy: 65000}, mode: 'exact', date: day(8)},
        {id: 'e5', title: 'Tickets', amount: 600000, paidBy: 'me', split: {me: 300000, u_lan: 150000, u_minh: 150000}, mode: 'shares', date: day(7)}
      ],
      settlements: [{id: 's1', from: 'u_huy', to: 'me', amount: 300000, date: day(5)}]
    }, {
      id: 'g_room', name: 'Apartment 302', icon: '🏠', inviteCode: 'M4TR9B', ownerUid: 'u_lan',
      members: [{uid: 'u_lan', name: 'Lucy'}, {uid: 'me', name: 'You'}],
      expenses: [
        {id: 'e6', title: 'Electricity & water', amount: 1250000, paidBy: 'me', split: eq(1250000, ['me', 'u_lan']), mode: 'equal', date: day(3)},
        {id: 'e7', title: 'Internet', amount: 250000, paidBy: 'u_lan', split: eq(250000, ['me', 'u_lan']), mode: 'equal', date: day(4)}
      ],
      settlements: []
    }];
    S.groupsSeeded = true;
  }

  /** Sample recurring transactions, debts and savings goals (plans.js). */
  function seedPlans(S) {
    const pad = n => String(n).padStart(2, '0');
    const day = n => { const d = new Date(); d.setDate(d.getDate() + n); return d.getFullYear() + '-' + pad(d.getMonth() + 1) + '-' + pad(d.getDate()); };
    S.recurring = [
      {id: 'rc_rent', type: 'expense', amount: 4500000, categoryId: 'c_housing', walletId: 'w_bank', note: 'Rent', freq: 'monthly', startDate: day(-55), auto: true},
      {id: 'rc_net', type: 'expense', amount: 250000, categoryId: 'c_bills', walletId: 'w_bank', note: 'Internet', freq: 'monthly', startDate: day(-40), auto: false},
      {id: 'rc_spotify', type: 'expense', amount: 59000, categoryId: 'c_entertainment', walletId: 'w_bank', note: 'Spotify', freq: 'monthly', startDate: day(-20), auto: true},
      {id: 'rc_salary', type: 'income', amount: 25000000, categoryId: 'c_salary', walletId: 'w_bank', note: 'Salary', freq: 'monthly', startDate: day(-62), auto: true}
    ];
    S.debts = [
      {id: 'd_minh', person: 'Mike', kind: 'lent', amount: 2000000, date: day(-20), dueDate: day(10), note: '', payments: [{date: day(-6), amount: 800000}]},
      {id: 'd_lan', person: 'Lucy', kind: 'lent', amount: 500000, date: day(-30), dueDate: day(-3), note: '', payments: []},
      {id: 'd_chi', person: 'Emma', kind: 'borrowed', amount: 3000000, date: day(-45), dueDate: day(25), note: '', payments: [{date: day(-15), amount: 1000000}]},
      {id: 'd_huy', person: 'Henry', kind: 'lent', amount: 300000, date: day(-60), dueDate: '', note: '', payments: [{date: day(-50), amount: 300000}]}
    ];
    S.goals = [
      {id: 'g_car', name: 'New car', icon: '🚗', target: 500000000, deadline: day(540), deposits: [{date: day(-60), amount: 150000000}, {date: day(-30), amount: 65000000}]},
      {id: 'g_trip', name: 'Trip to Japan', icon: '✈️', target: 40000000, deadline: day(320), deposits: [{date: day(-20), amount: 6000000}]},
      {id: 'g_fund', name: 'Emergency fund', icon: '🎯', target: 15000000, deadline: '', deposits: [{date: day(-90), amount: 10000000}, {date: day(-10), amount: 5000000}]}
    ];
    S.plansSeeded = true;
  }

  root.PFDemo = {active, dbName: active ? 'sapling-demo-v2' : 'personal-finance', seed, seedGroups, seedPlans};
})(typeof window !== 'undefined' ? window : globalThis);
