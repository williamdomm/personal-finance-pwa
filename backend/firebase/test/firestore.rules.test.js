// Security-rule tests against the Firestore emulator (npm test).
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, test } from 'node:test';
import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { collection, doc, getDoc, getDocs, query, setDoc, deleteDoc, serverTimestamp, where } from 'firebase/firestore';

let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-personal-finance',
    firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8') },
  });
});
after(() => env.cleanup());
beforeEach(() => env.clearFirestore());

const tx = (over = {}) => ({
  id: 't1', type: 'expense', amount: 45000, categoryId: 'c_food', walletId: 'w_bank', toWalletId: '',
  date: '2026-12-04', note: 'phở', createdAt: '2026-12-04T08:00:00Z', updatedAt: 1, deleted: 0,
  syncedAt: serverTimestamp(), ...over,
});

describe('users/{uid}', () => {
  test('owner can write and read a valid record', async () => {
    const db = env.authenticatedContext('alice').firestore();
    await assertSucceeds(setDoc(doc(db, 'users/alice/transactions/t1'), tx()));
    await assertSucceeds(getDoc(doc(db, 'users/alice/transactions/t1')));
  });

  test('other users and guests cannot read or write', async () => {
    await env.withSecurityRulesDisabled((c) => setDoc(doc(c.firestore(), 'users/alice/transactions/t1'), tx()));
    const bob = env.authenticatedContext('bob').firestore();
    const guest = env.unauthenticatedContext().firestore();
    await assertFails(getDoc(doc(bob, 'users/alice/transactions/t1')));
    await assertFails(setDoc(doc(bob, 'users/alice/transactions/t2'), tx({ id: 't2' })));
    await assertFails(getDoc(doc(guest, 'users/alice/transactions/t1')));
  });

  test('records must match their document id, table schema and carry the server time', async () => {
    const db = env.authenticatedContext('alice').firestore();
    await assertFails(setDoc(doc(db, 'users/alice/transactions/t1'), tx({ id: 'other' })));
    await assertFails(setDoc(doc(db, 'users/alice/transactions/t1'), tx({ extra: true })));
    await assertFails(setDoc(doc(db, 'users/alice/transactions/t1'), tx({ type: 'gift' })));
    await assertFails(setDoc(doc(db, 'users/alice/transactions/t1'), tx({ syncedAt: new Date(0) })));
    await assertFails(setDoc(doc(db, 'users/alice/unknown/x1'), { id: 'x1', updatedAt: 1, deleted: 0, syncedAt: serverTimestamp() }));
  });

  test('wallets, categories and budgets are accepted', async () => {
    const db = env.authenticatedContext('alice').firestore();
    const base = { updatedAt: 1, deleted: 0, syncedAt: serverTimestamp() };
    await assertSucceeds(setDoc(doc(db, 'users/alice/wallets/w_bank'), { id: 'w_bank', name: 'Bank', initial: 0, icon: '🏦', ...base }));
    await assertSucceeds(setDoc(doc(db, 'users/alice/categories/c_food'), { id: 'c_food', name: 'Food', type: 'expense', icon: '🍜', color: '#f00', ...base }));
    await assertSucceeds(setDoc(doc(db, 'users/alice/budgets/b1'), { id: 'b1', categoryId: 'c_food', limit: 3000000, ...base }));
  });

  test('recurring transactions, debts and goals are accepted and validated', async () => {
    const db = env.authenticatedContext('alice').firestore();
    const base = { updatedAt: 1, deleted: 0, syncedAt: serverTimestamp() };
    const rec = { id: 'rc1', type: 'expense', amount: 250000, categoryId: 'c_bills', walletId: 'w_bank', note: 'Internet',
      freq: 'monthly', startDate: '2026-12-04', lastDate: '', auto: 0, ...base };
    const debt = { id: 'd1', person: 'Minh', kind: 'lent', amount: 500000, date: '2026-12-01', dueDate: '', note: '',
      payments: [{ date: '2026-12-05', amount: 200000 }], ...base };
    const goal = { id: 'g1', name: 'Xe máy', icon: '🛵', target: 30000000, deadline: '2027-06-01',
      deposits: [{ date: '2026-12-05', amount: 1000000 }], ...base };
    await assertSucceeds(setDoc(doc(db, 'users/alice/recurring/rc1'), rec));
    await assertSucceeds(setDoc(doc(db, 'users/alice/debts/d1'), debt));
    await assertSucceeds(setDoc(doc(db, 'users/alice/goals/g1'), goal));
    await assertFails(setDoc(doc(db, 'users/alice/recurring/rc1'), { ...rec, freq: 'hourly' }));
    await assertFails(setDoc(doc(db, 'users/alice/debts/d1'), { ...debt, kind: 'gift' }));
    await assertFails(setDoc(doc(db, 'users/alice/goals/g1'), { ...goal, extra: 1 }));
    const bob = env.authenticatedContext('bob').firestore();
    await assertFails(getDoc(doc(bob, 'users/alice/debts/d1')));
  });

  test('records are never hard-deleted', async () => {
    const db = env.authenticatedContext('alice').firestore();
    await assertSucceeds(setDoc(doc(db, 'users/alice/transactions/t1'), tx()));
    await assertFails(deleteDoc(doc(db, 'users/alice/transactions/t1')));
  });

  test('server-only collections are closed to clients', async () => {
    const db = env.authenticatedContext('alice').firestore();
    await assertFails(getDoc(doc(db, 'ai_usage/alice')));
    await assertFails(setDoc(doc(db, 'ai_usage/alice'), { day: '2026-12-04', count: 0 }));
  });
});

describe('groups/{gid}', () => {
  beforeEach(() =>
    env.withSecurityRulesDisabled(async (c) => {
      const db = c.firestore();
      await setDoc(doc(db, 'groups/g1'), { name: 'Đà Lạt', ownerUid: 'alice', memberUids: ['alice', 'bob'], inviteCode: 'ABCDEF' });
      await setDoc(doc(db, 'groups/g1/expenses/e1'), { title: 'Lẩu', amount: 300000, paidBy: 'alice', split: { alice: 150000, bob: 150000 } });
      await setDoc(doc(db, 'groups/g1/settlements/s1'), { from: 'bob', to: 'alice', amount: 150000 });
    }),
  );

  test('members read the group, its expenses and settlements', async () => {
    const bob = env.authenticatedContext('bob').firestore();
    await assertSucceeds(getDoc(doc(bob, 'groups/g1')));
    await assertSucceeds(getDocs(collection(bob, 'groups/g1/expenses')));
    await assertSucceeds(getDoc(doc(bob, 'groups/g1/settlements/s1')));
    await assertSucceeds(getDocs(query(collection(bob, 'groups'), where('memberUids', 'array-contains', 'bob'))));
  });

  test('outsiders and guests read nothing', async () => {
    const eve = env.authenticatedContext('eve').firestore();
    const guest = env.unauthenticatedContext().firestore();
    await assertFails(getDoc(doc(eve, 'groups/g1')));
    await assertFails(getDocs(collection(eve, 'groups/g1/expenses')));
    await assertFails(getDocs(collection(eve, 'groups')));
    await assertFails(getDoc(doc(guest, 'groups/g1')));
  });

  test('nobody writes from the app, not even members', async () => {
    const alice = env.authenticatedContext('alice').firestore();
    await assertFails(setDoc(doc(alice, 'groups/g1'), { name: 'x', memberUids: ['alice'] }));
    await assertFails(setDoc(doc(alice, 'groups/g1/expenses/e2'), { title: 'x', amount: 1 }));
    await assertFails(deleteDoc(doc(alice, 'groups/g1/settlements/s1')));
    await assertFails(getDoc(doc(alice, 'invites/ABCDEF')));
  });
});
