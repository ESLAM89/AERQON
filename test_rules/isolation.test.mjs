// Security-rules tests: one company must never read or change another company's data, and nobody may
// raise his own role or plan. Run:  cd test_rules && npm test   (starts the Firestore emulator)
import { readFileSync } from 'node:fs';
import { test, before, after, beforeEach } from 'node:test';
import { initializeTestEnvironment, assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  doc, getDoc, setDoc, updateDoc, deleteDoc, collection, getDocs, query, where, collectionGroup,
  serverTimestamp, writeBatch, Timestamp,
} from 'firebase/firestore';

let env;
const A = 'stationA', B = 'stationB';

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'aerqon-rules-test',
    firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8'), host: '127.0.0.1', port: 8080 },
  });
});
after(async () => env.cleanup());

const member = (uid, role, extra = {}) => ({ uid, role, active: true, email: `${uid}@x.com`, name: uid, ...extra });

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    const paid = { name: 'X', status: 'active', plan: 'paid', features: ['finance', 'banking', 'einvoice', 'inventory', 'fleet', 'hr', 'qc', 'multiBranch'], ownerUid: 'x' };
    await setDoc(doc(db, 'stations', A), { ...paid, name: 'A', ownerUid: 'mgrA' });
    await setDoc(doc(db, 'stations', B), { ...paid, name: 'B', ownerUid: 'mgrB' });
    await setDoc(doc(db, `stations/${A}/members/mgrA`), member('mgrA', 'manager'));
    await setDoc(doc(db, `stations/${A}/members/accA`), member('accA', 'accountant'));
    await setDoc(doc(db, `stations/${A}/members/exeA`), member('exeA', 'execution'));
    await setDoc(doc(db, `stations/${A}/members/offA`), member('offA', 'accountant', { active: false }));
    await setDoc(doc(db, `stations/${B}/members/mgrB`), member('mgrB', 'manager'));
    for (const t of [A, B]) {
      await setDoc(doc(db, `stations/${t}/treasury/t1`), { type: 'in', amount: 1000 });
      await setDoc(doc(db, `stations/${t}/customers/c1`), { name: 'cust', totalSales: 0 });
      await setDoc(doc(db, `stations/${t}/tickets/k1`), { qty: 8, status: 'delivered' });
      await setDoc(doc(db, `stations/${t}/settings/company`), { legalName: t });
      await setDoc(doc(db, `stations/${t}/meta/treasury`), { balance: 1000 });
    }
    // an expired paid station
    await setDoc(doc(db, 'stations', 'expired'), { name: 'E', status: 'active', plan: 'paid', features: ['finance'], paidUntil: Timestamp.fromDate(new Date(2020, 0, 1)) });
    await setDoc(doc(db, 'stations/expired/members/mgrE'), member('mgrE', 'manager'));
  });
});

const as = (uid) => env.authenticatedContext(uid).firestore();
const anon = () => env.unauthenticatedContext().firestore();

// ---------------------------------------------------------------- isolation between companies

test('manager of A cannot read any data of B', async () => {
  const db = as('mgrA');
  for (const p of ['treasury/t1', 'customers/c1', 'tickets/k1', 'settings/company', 'meta/treasury', 'members/mgrB']) {
    await assertFails(getDoc(doc(db, `stations/${B}/${p}`)));
  }
  await assertFails(getDoc(doc(db, 'stations', B)));
  await assertFails(getDocs(collection(db, `stations/${B}/treasury`)));
});

test('manager of A cannot write into B', async () => {
  const db = as('mgrA');
  await assertFails(setDoc(doc(db, `stations/${B}/treasury/new`), { type: 'out', amount: 5 }));
  await assertFails(updateDoc(doc(db, `stations/${B}/meta/treasury`), { balance: 0 }));
  await assertFails(updateDoc(doc(db, `stations/${B}/customers/c1`), { totalSales: 99 }));
  await assertFails(setDoc(doc(db, `stations/${B}/tickets/new`), { qty: 8 }));
});

test('manager of A cannot make himself a member of B', async () => {
  const db = as('mgrA');
  await assertFails(setDoc(doc(db, `stations/${B}/members/mgrA`), member('mgrA', 'manager')));
  await assertFails(setDoc(doc(db, `stations/${B}/members/mgrA`), member('mgrA', 'generalManager')));
});

test('signed-out visitors and strangers read nothing', async () => {
  for (const db of [anon(), as('stranger')]) {
    await assertFails(getDoc(doc(db, 'stations', A)));
    await assertFails(getDoc(doc(db, `stations/${A}/treasury/t1`)));
    await assertFails(getDoc(doc(db, `stations/${A}/settings/company`)));
    await assertFails(getDocs(collection(db, `stations/${A}/customers`)));
  }
});

test('login lookup returns only your own memberships', async () => {
  await assertSucceeds(getDocs(query(collectionGroup(as('mgrA'), 'members'), where('uid', '==', 'mgrA'))));
  await assertFails(getDocs(query(collectionGroup(as('mgrA'), 'members'), where('uid', '==', 'mgrB'))));
  await assertFails(getDocs(collectionGroup(as('mgrA'), 'members')));
});

// ---------------------------------------------------------------- inside one company

test('members do their job inside their own company', async () => {
  await assertSucceeds(getDoc(doc(as('mgrA'), `stations/${A}/treasury/t1`)));
  await assertSucceeds(getDoc(doc(as('accA'), `stations/${A}/treasury/t1`)));
  await assertSucceeds(setDoc(doc(as('accA'), `stations/${A}/treasury/t2`), { type: 'out', amount: 5 }));
  await assertSucceeds(getDoc(doc(as('exeA'), `stations/${A}/tickets/k1`)));
});

test('roles are respected: execution cannot see the treasury', async () => {
  await assertFails(getDoc(doc(as('exeA'), `stations/${A}/treasury/t1`)));
  await assertFails(setDoc(doc(as('exeA'), `stations/${A}/treasury/x`), { type: 'out', amount: 1 }));
});

test('a deactivated member loses access', async () => {
  await assertFails(getDoc(doc(as('offA'), `stations/${A}/treasury/t1`)));
});

test('nobody raises his own role or grants himself collections', async () => {
  await assertFails(updateDoc(doc(as('accA'), `stations/${A}/members/accA`), { role: 'manager' }));
  await assertFails(updateDoc(doc(as('accA'), `stations/${A}/members/accA`), { allowCollections: ['members'] }));
  await assertFails(updateDoc(doc(as('exeA'), `stations/${A}/members/exeA`), { role: 'generalManager' }));
});

test('nothing can be deleted', async () => {
  await assertFails(deleteDoc(doc(as('mgrA'), `stations/${A}/treasury/t1`)));
  await assertFails(deleteDoc(doc(as('mgrA'), `stations/${A}/tickets/k1`)));
  await assertFails(deleteDoc(doc(as('mgrA'), `stations/${A}/members/accA`)));
});

// ---------------------------------------------------------------- plans and licences

test('a company cannot change its own plan or features', async () => {
  await assertFails(updateDoc(doc(as('mgrA'), 'stations', A), { plan: 'paid', paidUntil: Timestamp.fromDate(new Date(2099, 0, 1)) }));
  await assertFails(updateDoc(doc(as('mgrA'), 'stations', A), { features: ['finance', 'intelligence'] }));
});

test('nobody makes himself platform admin', async () => {
  await assertFails(setDoc(doc(as('mgrA'), 'platformAdmins', 'mgrA'), { at: 1 }));
});

test('an expired subscription cannot write', async () => {
  await assertFails(setDoc(doc(as('mgrE'), 'stations/expired/treasury/x'), { type: 'in', amount: 1 }));
});

test('a new trial cannot claim a paid plan or a long trial', async () => {
  const db = as('newUser');
  const st = (over) => {
    const b = writeBatch(db);
    b.set(doc(db, 'stations', 'mine'), {
      name: 'N', status: 'active', plan: 'trial', trialDays: 7, features: ['finance'], limits: { maxTickets: 50 },
      ownerUid: 'newUser', createdAt: serverTimestamp(), ...over,
    });
    b.set(doc(db, 'trials', 'newUser'), { stationId: 'mine', createdAt: serverTimestamp() });
    return b.commit();
  };
  await assertFails(st({ plan: 'paid' }));
  await assertFails(st({ trialDays: 365 }));
  await assertFails(st({ limits: { maxTickets: 100000 } }));
  await assertSucceeds(st({}));
});

// ---------------------------------------------------------------- independent branches

test('cannot create a "branch" under someone else\'s company', async () => {
  const db = as('mgrB');
  const b = writeBatch(db);
  b.set(doc(db, 'stations', 'fakeBranch'), { name: 'F', status: 'active', parentId: A, parentName: 'A', ownerUid: 'mgrB', createdAt: serverTimestamp() });
  b.set(doc(db, `stations/${A}/childStations/fakeBranch`), { name: 'F', ownerUid: 'mgrB', createdAt: serverTimestamp() });
  await assertFails(b.commit());
});

test('cannot register yourself as a branch member of another company', async () => {
  await assertFails(setDoc(doc(as('mgrB'), `stations/${A}/branchMembers/mgrB`), { childId: B, createdAt: serverTimestamp() }));
});

// ---------------------------------------------------------------- join requests

test('a join request is pending only; the applicant cannot approve himself', async () => {
  const db = as('newbie');
  await assertFails(setDoc(doc(db, `stations/${A}/joinRequests/newbie`), { uid: 'newbie', email: 'n', name: 'n', requestedRole: 'manager', status: 'approved' }));
  await assertSucceeds(setDoc(doc(db, `stations/${A}/joinRequests/newbie`), { uid: 'newbie', email: 'n', name: 'n', requestedRole: 'accountant', status: 'pending' }));
  await assertFails(updateDoc(doc(db, `stations/${A}/joinRequests/newbie`), { status: 'approved' }));
  await assertFails(setDoc(doc(db, `stations/${A}/members/newbie`), member('newbie', 'manager')));
});

// ---------------------------------------------------------------- every role can still do its own work
// (guards against rules so heavy they hit Firestore's evaluation limits and refuse legitimate writes)
test('each role writes what its job needs', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const [uid, role] of [['stoA', 'storekeeper'], ['fltA', 'fleet'], ['finA', 'financeManager'], ['audA', 'auditor'],
      ['opsA', 'operations'], ['labA', 'lab'], ['qmA', 'qualityManager'], ['gmA', 'generalManager'], ['repA', 'reports']]) {
      await setDoc(doc(db, `stations/${A}/members/${uid}`), member(uid, role));
    }
    await setDoc(doc(db, `stations/${A}/purchases/p1`), { qty: 1 });
    await setDoc(doc(db, `stations/${A}/materials/m1`), { stockQty: 10 });
    await setDoc(doc(db, `stations/${A}/fuel/f1`), { amount: 1 });
  });
  const ok = [
    ['stoA', 'purchases/p2', { qty: 5 }], ['stoA', 'materials/m2', { stockQty: 1 }], ['stoA', 'stockAdjustments/s1', { qty: 1 }],
    ['stoA', 'suppliers/s1', { name: 's' }],
    ['fltA', 'fuel/f2', { amount: 1 }], ['fltA', 'maintenance/x', { amount: 1 }], ['fltA', 'equipment/e1', { name: 'e' }],
    ['finA', 'treasury/x', { type: 'in', amount: 1 }], ['finA', 'bankTx/x', { amount: 1 }], ['finA', 'invoices/x', { total: 1 }],
    ['finA', 'employees/x', { name: 'e' }], ['finA', 'journal/x', { memo: 'm' }], ['finA', 'dailyCosts/x', { day: 1 }],
    ['finA', 'purchases/p3', { qty: 1 }], ['finA', 'supplierPayments/x', { amount: 1 }],
    ['audA', 'treasury/y', { type: 'in', amount: 1 }],
    ['opsA', 'equipment/e2', { name: 'e' }], ['opsA', 'batches/b1', { qty: 1 }], ['opsA', 'pumpBookings/x', { a: 1 }],
    ['labA', 'concreteTests/x', { a: 1 }], ['labA', 'mixDesigns/x', { a: 1 }], ['qmA', 'cubeReports/x', { a: 1 }],
    ['gmA', 'branches/x', { name: 'b' }], ['gmA', 'settings/company', { legalName: 'z' }],
  ];
  for (const [uid, path, data] of ok) {
    try {
      await assertSucceeds(setDoc(doc(as(uid), `stations/${A}/${path}`), data));
    } catch (e) {
      throw new Error(`${uid} could not write ${path}: ${e.message.split('\n')[0]}`);
    }
  }
  // approvers apply a reviewed correction to an existing supply receipt / fuel entry
  await assertSucceeds(updateDoc(doc(as('audA'), `stations/${A}/purchases/p1`), { qty: 2 }));
  await assertSucceeds(updateDoc(doc(as('audA'), `stations/${A}/fuel/f1`), { amount: 2 }));
  // a feature the company has not paid for stays locked, even for the general manager
  await assertFails(setDoc(doc(as('gmA'), `stations/${A}/recommendations/x`), { a: 1 }));
  // reports reads production, but purchases only with the paid analytics feature
  await assertSucceeds(getDoc(doc(as('repA'), `stations/${A}/tickets/k1`)));
  await assertFails(getDoc(doc(as('repA'), `stations/${A}/purchases/p1`)));
});

test('journal postings and monthly totals: finance reads, nobody in the app writes', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), `stations/${A}/ledgerMonths/2026-12`), { dr: { 1100: 5 } });
    await setDoc(doc(ctx.firestore(), `stations/${A}/postings/treasury__t1`), { lines: [] });
  });
  await assertSucceeds(getDoc(doc(as('accA'), `stations/${A}/ledgerMonths/2026-12`)));
  await assertSucceeds(getDoc(doc(as('accA'), `stations/${A}/postings/treasury__t1`)));
  for (const uid of ['accA', 'mgrA']) {
    await assertFails(setDoc(doc(as(uid), `stations/${A}/ledgerMonths/2026-12`), { dr: { 1100: 999999 } }));
    await assertFails(setDoc(doc(as(uid), `stations/${A}/postings/fake`), { lines: [] }));
  }
  await assertFails(getDoc(doc(as('exeA'), `stations/${A}/ledgerMonths/2026-12`)));
  await assertFails(getDoc(doc(as('mgrB'), `stations/${A}/ledgerMonths/2026-12`)));
});

test('concrete exchange with other plants: production records it, other stations cannot see it, nobody deletes', async () => {
  const p = doc(as('exeA'), `stations/${A}/partnerStations/p1`);
  await assertSucceeds(setDoc(p, { name: 'محطة النور', openingBalance: 0 }));
  const m = doc(as('exeA'), `stations/${A}/concreteExchange/m1`);
  await assertSucceeds(setDoc(m, { direction: 'out', partnerId: 'p1', qty: 12, driverName: 'محمود' }));
  await assertSucceeds(updateDoc(m, { driverName: 'سيد' }));
  await assertSucceeds(getDoc(doc(as('accA'), `stations/${A}/concreteExchange/m1`)));
  await assertFails(getDoc(doc(as('mgrB'), `stations/${A}/concreteExchange/m1`)));
  await assertFails(setDoc(doc(as('mgrB'), `stations/${A}/concreteExchange/x`), { qty: 1 }));
  await assertFails(deleteDoc(m));
});

test('free-plan archive: members store files in chunks; written once; other companies see nothing', async () => {
  const blob = doc(as('accA'), `stations/${A}/documentBlobs/f1_0`);
  await assertSucceeds(setDoc(blob, { fileId: 'f1', i: 0, data: 'x', createdBy: 'accA' }));
  await assertFails(setDoc(doc(as('accA'), `stations/${A}/documentBlobs/f2_0`), { fileId: 'f2', i: 0, data: 'x', createdBy: 'mgrA' }));
  await assertFails(updateDoc(blob, { data: 'changed' }));
  await assertSucceeds(getDoc(doc(as('accA'), `stations/${A}/documentBlobs/f1_0`)));
  await assertFails(getDoc(doc(as('mgrB'), `stations/${A}/documentBlobs/f1_0`)));
  await assertFails(deleteDoc(blob));
});

test('backups: only the owner makes and reads them', async () => {
  const idx = { name: 'b.json.gz', chunks: 1, createdBy: 'mgrA' };
  await assertSucceeds(setDoc(doc(as('mgrA'), `stations/${A}/backups/b1`), idx));
  await assertSucceeds(setDoc(doc(as('mgrA'), `stations/${A}/backupBlobs/b1_0`), { data: 'x', createdBy: 'mgrA' }));
  await assertSucceeds(getDoc(doc(as('mgrA'), `stations/${A}/backupBlobs/b1_0`)));
  await assertFails(getDoc(doc(as('accA'), `stations/${A}/backups/b1`)));
  await assertFails(getDoc(doc(as('accA'), `stations/${A}/backupBlobs/b1_0`)));
  await assertFails(setDoc(doc(as('accA'), `stations/${A}/backups/b2`), { ...idx, createdBy: 'accA' }));
  await assertFails(getDoc(doc(as('mgrB'), `stations/${A}/backups/b1`)));
  await assertFails(updateDoc(doc(as('mgrA'), `stations/${A}/backups/b1`), { name: 'x' }));
});

test('app releases: everyone signed in reads, only the platform owner publishes', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'platformAdmins/dev'), { at: 1 });
    await setDoc(doc(ctx.firestore(), 'appReleases/3'), { version: '0.3.0', build: 3 });
  });
  await assertSucceeds(getDoc(doc(as('exeA'), 'appReleases/3')));
  await assertFails(getDoc(doc(anon(), 'appReleases/3')));
  await assertFails(setDoc(doc(as('mgrA'), 'appReleases/4'), { version: '0.4.0', build: 4 }));
  await assertSucceeds(setDoc(doc(as('dev'), 'appReleases/4'), { version: '0.4.0', build: 4 }));
});

// ---------------------------------------------------------------- account and company deletion

test('account deletion: a user deletes only his own profile, memberships and join requests', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'users/accA'), { email: 'accA@x.com' });
    await setDoc(doc(db, 'users/mgrB'), { email: 'mgrB@x.com' });
    await setDoc(doc(db, `stations/${B}/joinRequests/accA`), { uid: 'accA', status: 'pending' });
  });
  const db = as('accA');
  // finds his memberships and requests everywhere
  const mine = await getDocs(query(collectionGroup(db, 'members'), where('uid', '==', 'accA')));
  if (mine.size !== 1) throw new Error(`expected 1 membership, got ${mine.size}`);
  await assertSucceeds(getDocs(query(collectionGroup(db, 'joinRequests'), where('uid', '==', 'accA'))));
  await assertSucceeds(deleteDoc(doc(db, `stations/${A}/members/accA`)));
  await assertSucceeds(deleteDoc(doc(db, `stations/${B}/joinRequests/accA`)));
  await assertSucceeds(deleteDoc(doc(db, 'users/accA')));
  // never someone else's
  await assertFails(deleteDoc(doc(db, `stations/${A}/members/exeA`)));
  await assertFails(deleteDoc(doc(db, 'users/mgrB')));
});

test('company deletion: only the creator, only after starting it, and only his own company', async () => {
  // before starting, the creator still cannot delete records
  await assertFails(deleteDoc(doc(as('mgrA'), `stations/${A}/treasury/t1`)));
  // another member cannot start it, nor can the creator set anything else with it
  await assertFails(updateDoc(doc(as('accA'), `stations/${A}`), { deletingBy: 'accA', deletingAt: serverTimestamp() }));
  await assertFails(updateDoc(doc(as('mgrA'), `stations/${A}`), { deletingBy: 'mgrA', deletingAt: serverTimestamp(), plan: 'paid', paidUntil: null }));
  await assertFails(updateDoc(doc(as('mgrB'), `stations/${A}`), { deletingBy: 'mgrB', deletingAt: serverTimestamp() }));
  // the creator starts it
  await assertSucceeds(updateDoc(doc(as('mgrA'), `stations/${A}`), { deletingBy: 'mgrA', deletingAt: serverTimestamp() }));
  // now he reads and deletes every record, other members still cannot
  await assertFails(deleteDoc(doc(as('accA'), `stations/${A}/treasury/t1`)));
  await assertSucceeds(getDocs(collection(as('mgrA'), `stations/${A}/postings`)));
  for (const p of ['treasury/t1', 'tickets/k1', 'customers/c1', 'settings/company', 'meta/treasury', 'members/accA', 'members/mgrA']) {
    await assertSucceeds(deleteDoc(doc(as('mgrA'), `stations/${A}/${p}`)));
  }
  await assertSucceeds(deleteDoc(doc(as('mgrA'), `stations/${A}`)));
  // and nothing of company B
  await assertFails(deleteDoc(doc(as('mgrA'), `stations/${B}/treasury/t1`)));
  await assertFails(deleteDoc(doc(as('mgrA'), `stations/${B}`)));
});
