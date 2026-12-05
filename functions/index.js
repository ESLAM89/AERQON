// AERQON server side (Cloud Functions, 2nd gen).
//  1. postRecord: every financial record a station writes is posted to the double-entry journal
//     (stations/{t}/postings/{coll}__{id}) and its effect is added to the monthly account totals
//     (stations/{t}/ledgerMonths/{yyyy-MM}: dr.<account> / cr.<account>). Trial balance, income statement and
//     balance sheet then read ~12 small documents a year instead of every record: exact at any size, and cheap.
//  2. rebuildLedger: writing stations/{t}/meta/ledgerRebuild rebuilds the postings of a station from scratch
//     (first install on existing data, or after a correction).
// The app cannot write postings / ledgerMonths (security rules); only this code can.
import { initializeApp } from 'firebase-admin/app';
import { getFirestore, FieldValue, Timestamp } from 'firebase-admin/firestore';
import { onDocumentWritten } from 'firebase-functions/v2/firestore';
import { setGlobalOptions, logger } from 'firebase-functions/v2';
import { SOURCES, postingOf, totalsDelta, samePosting } from './posting.js';

initializeApp();
const db = getFirestore();
// Same region as the database keeps it fast and avoids cross-region traffic. Change if Firestore is elsewhere.
setGlobalOptions({ region: process.env.FUNCTION_REGION || 'europe-west1', maxInstances: 20 });

const postingId = (coll, id) => `${coll}__${id}`;

function toStored(p, coll, id) {
  return {
    date: Timestamp.fromDate(p.date),
    memo: p.memo,
    by: p.by,
    source: coll,
    sourceId: id,
    lines: p.lines,
    accounts: [...new Set(p.lines.map((l) => l.a))],
  };
}
const fromStored = (d) => (d ? { date: d.date.toDate(), memo: d.memo, by: d.by, lines: d.lines } : null);

/** Average purchase price of a material (kept on the material by this code). */
async function avgCost(tx, t, materialId) {
  if (!materialId) return 0;
  const m = await tx.get(db.doc(`stations/${t}/materials/${materialId}`));
  const q = m.get('costQty') || 0, v = m.get('costValue') || 0;
  return q > 0 ? v / q : 0;
}

async function postRecord(event, coll) {
    const { t, id } = event.params;
    const after = event.data.after.exists ? event.data.after.data() : null;
    const before = event.data.before.exists ? event.data.before.data() : null;

    await db.runTransaction(async (tx) => {
      const pRef = db.doc(`stations/${t}/postings/${postingId(coll, id)}`);
      const prevSnap = await tx.get(pRef);
      const prev = prevSnap.exists ? fromStored(prevSnap.data()) : null;

      // purchases also move the material's running average cost
      let matDelta = null;
      if (coll === 'purchases') {
        const val = (r) => (r && !(r.voided === true) ? ('net' in r ? Number(r.net) || 0 : (Number(r.qty) || 0) * (Number(r.unitPrice) || 0)) : 0);
        const qty = (r) => (r && !(r.voided === true) ? Number(r.qty) || 0 : 0);
        const applied = prevSnap.exists ? prevSnap.get('applied') : null; // what this purchase already added
        const now = { m: after?.materialId || '', q: qty(after), v: val(after) };
        if (!applied || applied.m !== now.m || applied.q !== now.q || applied.v !== now.v) matDelta = { applied, now };
      }
      const ctx = coll === 'materialIssues' ? { avgCost: await avgCost(tx, t, after?.materialId) } : {};
      // an issue keeps the cost it was posted with unless its quantity / material changed
      if (coll === 'materialIssues' && prevSnap.exists && before && after
          && before.qty === after.qty && before.materialId === after.materialId && !!before.voided === !!after.voided) {
        return;
      }
      const next = postingOf(coll, after, ctx);
      if (samePosting(prev, next) && !matDelta) return; // retried or unrelated field changed

      for (const [month, fields] of totalsDelta(prev, next)) {
        const upd = {};
        for (const [k, v] of fields) upd[k] = FieldValue.increment(v);
        tx.set(db.doc(`stations/${t}/ledgerMonths/${month}`), { ...expand(upd), month }, { merge: true });
      }
      if (matDelta) {
        const { applied, now } = matDelta;
        if (applied?.m) {
          tx.set(db.doc(`stations/${t}/materials/${applied.m}`), { costQty: FieldValue.increment(-applied.q), costValue: FieldValue.increment(-applied.v) }, { merge: true });
        }
        if (now.m) {
          tx.set(db.doc(`stations/${t}/materials/${now.m}`), { costQty: FieldValue.increment(now.q), costValue: FieldValue.increment(now.v) }, { merge: true });
        }
      }
      const extra = coll === 'purchases' ? { applied: matDelta ? matDelta.now : prevSnap.get('applied') } : {};
      if (next) tx.set(pRef, { ...toStored(next, coll, id), ...extra });
      else if (coll === 'purchases') tx.set(pRef, { lines: [], accounts: [], source: coll, sourceId: id, date: Timestamp.fromDate(new Date(2000, 0, 1)), ...extra });
      else if (prevSnap.exists) tx.delete(pRef);
    });
}

// One trigger per financial collection (so the function's own writes never wake it up again).
const trigger = (coll) => onDocumentWritten({ document: `stations/{t}/${coll}/{id}`, retry: true }, (e) => postRecord(e, coll));
export const postTreasury = trigger('treasury');
export const postBankTx = trigger('bankTx');
export const postTickets = trigger('tickets');
export const postPurchases = trigger('purchases');
export const postInvoices = trigger('invoices');
export const postCustomerPayments = trigger('customerPayments');
export const postSupplierPayments = trigger('supplierPayments');
export const postMaterialIssues = trigger('materialIssues');
export const postCustomers = trigger('customers');
export const postSuppliers = trigger('suppliers');
export const postJournal = trigger('journal');

/** 'dr.1100' -> { dr: { '1100': v } } so merge writes nested maps. */
function expand(flat) {
  const out = {};
  for (const [k, v] of Object.entries(flat)) {
    const [side, acc] = k.split('.');
    (out[side] ??= {})[acc] = v;
  }
  return out;
}

// ---------------------------------------------------------------- full rebuild

async function deleteAll(path) {
  for (;;) {
    const snap = await db.collection(path).limit(400).get();
    if (snap.empty) return;
    const b = db.batch();
    snap.docs.forEach((d) => b.delete(d.ref));
    await b.commit();
  }
}

async function* allDocs(path) {
  let last = null;
  for (;;) {
    let q = db.collection(path).orderBy('__name__').limit(1000);
    if (last) q = q.startAfter(last);
    const snap = await q.get();
    if (snap.empty) return;
    for (const d of snap.docs) yield d;
    last = snap.docs[snap.docs.length - 1];
  }
}

export async function rebuild(t) {
  await deleteAll(`stations/${t}/postings`);
  await deleteAll(`stations/${t}/ledgerMonths`);
  // material average cost from all purchases first
  const mats = new Map();
  for await (const d of allDocs(`stations/${t}/purchases`)) {
    const r = d.data();
    if (r.voided === true || !r.materialId) continue;
    const m = mats.get(r.materialId) || { q: 0, v: 0 };
    m.q += Number(r.qty) || 0;
    m.v += 'net' in r ? Number(r.net) || 0 : (Number(r.qty) || 0) * (Number(r.unitPrice) || 0);
    mats.set(r.materialId, m);
  }
  let batch = db.batch(), ops = 0, count = 0;
  const flush = async () => { if (ops) await batch.commit(); batch = db.batch(); ops = 0; };
  for (const [id, m] of mats) {
    batch.set(db.doc(`stations/${t}/materials/${id}`), { costQty: m.q, costValue: m.v }, { merge: true });
    if (++ops >= 400) await flush();
  }
  const totals = new Map(); // month -> Map(field -> value)
  for (const coll of SOURCES) {
    for await (const d of allDocs(`stations/${t}/${coll}`)) {
      const r = d.data();
      const m = mats.get(r.materialId);
      const p = postingOf(coll, r, { avgCost: m && m.q > 0 ? m.v / m.q : 0 });
      const extra = coll === 'purchases'
        ? { applied: { m: r.materialId || '', q: r.voided === true ? 0 : Number(r.qty) || 0, v: r.voided === true ? 0 : ('net' in r ? Number(r.net) || 0 : (Number(r.qty) || 0) * (Number(r.unitPrice) || 0)) } }
        : {};
      if (!p && coll !== 'purchases') continue;
      if (p) {
        for (const [month, f] of totalsDelta(null, p)) {
          if (!totals.has(month)) totals.set(month, new Map());
          const tm = totals.get(month);
          for (const [k, v] of f) tm.set(k, (tm.get(k) || 0) + v);
        }
      }
      batch.set(db.doc(`stations/${t}/postings/${postingId(coll, d.id)}`),
        p ? { ...toStored(p, coll, d.id), ...extra } : { lines: [], accounts: [], source: coll, sourceId: d.id, date: Timestamp.fromDate(new Date(2000, 0, 1)), ...extra });
      count++;
      if (++ops >= 400) await flush();
    }
  }
  for (const [month, f] of totals) {
    const flat = {};
    for (const [k, v] of f) flat[k] = Math.round(v * 100) / 100;
    batch.set(db.doc(`stations/${t}/ledgerMonths/${month}`), { ...expand(flat), month });
    if (++ops >= 400) await flush();
  }
  await flush();
  return count;
}

export const rebuildLedger = onDocumentWritten(
  { document: 'stations/{t}/meta/ledgerRebuild', timeoutSeconds: 540, memory: '1GiB' },
  async (event) => {
    const after = event.data.after.exists ? event.data.after.data() : null;
    if (!after || after.status !== 'requested') return;
    const ref = event.data.after.ref;
    const t = event.params.t;
    await ref.update({ status: 'running', startedAt: FieldValue.serverTimestamp() });
    try {
      const n = await rebuild(t);
      await ref.update({ status: 'done', records: n, finishedAt: FieldValue.serverTimestamp() });
      logger.info(`ledger rebuilt for ${t}: ${n} records`);
    } catch (e) {
      logger.error(e);
      await ref.update({ status: 'failed', error: String(e?.message || e), finishedAt: FieldValue.serverTimestamp() });
    }
  },
);
