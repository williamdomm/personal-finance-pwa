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

  root.PFDemo = {active, dbName: active ? 'personal-finance-demo' : 'personal-finance', seed};
})(typeof window !== 'undefined' ? window : globalThis);
