// End-to-end on the emulators: records written like the app writes them -> the server posts them.
// Run from the repo root: npx firebase emulators:exec --only firestore,functions "node --test functions/integration.test.mjs"
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { initializeApp } from 'firebase-admin/app';
import { getFirestore, Timestamp } from 'firebase-admin/firestore';

initializeApp({ projectId: process.env.GCLOUD_PROJECT || 'aerqon-app' });
const db = getFirestore();
const T = 'itStation';
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
async function until(fn, ms = 20000) {
  const end = Date.now() + ms;
  for (;;) { const v = await fn(); if (v) return v; if (Date.now() > end) return v; await wait(400); }
}
const month = async (m) => (await db.doc(`stations/${T}/ledgerMonths/${m}`).get()).data() || {};

test('server posts records and keeps monthly totals', async () => {
  const d = Timestamp.fromDate(new Date(2026, 11, 2));
  await db.doc(`stations/${T}/purchases/p1`).set({ supplierName: 'S', materialId: 'cem', qty: 10, unitPrice: 100, net: 1000, vat: 140, total: 1140, date: d });
  await db.doc(`stations/${T}/tickets/k1`).set({ ticketNo: '1', customerName: 'C', qty: 8, unitPrice: 500, createdAt: d });
  await db.doc(`stations/${T}/treasury/x1`).set({ type: 'out', amount: 700, statement: 'سولار', refType: 'fuel', date: d });
  await db.doc(`stations/${T}/treasury/x2`).set({ type: 'in', amount: 3000, refType: 'customerPayments', date: d });
  await db.doc(`stations/${T}/customerPayments/cp`).set({ customerName: 'C', amount: 3000, method: 'cash', date: d });

  const m = await until(async () => { const x = await month('2026-12'); return x.dr?.['1300'] === 4000 && x.cr?.['1100'] === 700 && x.dr?.['1100'] === 3000 ? x : null; });
  assert.ok(m, 'totals not posted');
  assert.equal(m.dr['1400'], 1000);
  assert.equal(m.cr['2100'], 1140);
  assert.equal(m.cr['4100'], 4000);
  const cem = await until(async () => { const x = (await db.doc(`stations/${T}/materials/cem`).get()).data(); return x?.costQty === 10 ? x : null; });
  assert.equal(cem.costValue, 1000);

  // stock issue costed at the average purchase price
  await db.doc(`stations/${T}/materialIssues/i1`).set({ materialId: 'cem', qty: 4, source: 'production', date: d });
  assert.ok(await until(async () => (await month('2026-12')).dr?.['5100'] === 400), 'issue not costed');

  // edit: 700 -> 650 moves only the difference
  await db.doc(`stations/${T}/treasury/x1`).update({ amount: 650 });
  assert.ok(await until(async () => (await month('2026-12')).cr?.['1100'] === 650), 'edit not applied');
  // void: removes it
  await db.doc(`stations/${T}/treasury/x1`).update({ voided: true, amount: 0 });
  assert.ok(await until(async () => (await month('2026-12')).cr?.['1100'] === 0), 'void not applied');
  const p = await db.doc(`stations/${T}/postings/treasury__x1`).get();
  assert.equal(p.exists, false);
  // a payment's treasury row is not posted twice
  assert.equal((await db.doc(`stations/${T}/postings/treasury__x2`).get()).exists, false);
});

test('rebuild from scratch gives the same totals', async () => {
  const before = await month('2026-12');
  await db.doc(`stations/${T}/meta/ledgerRebuild`).set({ status: 'requested' });
  const done = await until(async () => { const x = (await db.doc(`stations/${T}/meta/ledgerRebuild`).get()).data(); return x?.status === 'done' ? x : null; }, 60000);
  assert.ok(done, 'rebuild did not finish');
  const after = await month('2026-12');
  for (const side of ['dr', 'cr']) {
    for (const k of new Set([...Object.keys(before[side] || {}), ...Object.keys(after[side] || {})])) {
      assert.ok(Math.abs((before[side]?.[k] || 0) - (after[side]?.[k] || 0)) < 0.01, `${side}.${k}: ${before[side]?.[k]} vs ${after[side]?.[k]}`);
    }
  }
});
