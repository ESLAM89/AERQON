// Double-entry posting of ONE record (same rules as lib/features/accounting/domain/ledger.dart).
// Pure: no Firebase, so it is unit-tested in posting.test.mjs.

export const SOURCES = [
  'treasury', 'bankTx', 'tickets', 'purchases', 'invoices', 'customerPayments', 'supplierPayments',
  'materialIssues', 'customers', 'suppliers', 'journal',
];

const n = (r, k) => {
  const v = r?.[k];
  if (typeof v === 'number') return v;
  if (typeof v === 'string') return Number(v) || 0;
  return 0;
};
const s = (r, k) => (r?.[k] == null ? '' : String(r[k]));
const toDate = (v) => {
  if (!v) return null;
  if (v instanceof Date) return v;
  if (typeof v.toDate === 'function') return v.toDate();
  if (typeof v === 'string') { const d = new Date(v); return isNaN(d) ? null : d; }
  if (typeof v._seconds === 'number') return new Date(v._seconds * 1000);
  return null;
};
const dateOf = (r, k = 'date') => toDate(r[k]) ?? toDate(r.createdAt) ?? new Date(2000, 0, 1);
const dead = (r) => r.voided === true || s(r, 'status') === 'cancelled' || s(r, 'status') === 'void';
const by = (r) => s(r, 'createdByName') || s(r, 'byName');
export const OPENING = new Date(2000, 0, 1);

function counter(r, isIn) {
  const chosen = s(r, 'account');
  if (chosen) return chosen;
  switch (s(r, 'refType')) {
    case 'transfer': return '1900';
    case 'salaryPayments': return '5300';
    case 'cheques': return isIn ? '1350' : '2150';
    case 'fuel': return '5210';
    case 'maintenance': return '5220';
    case 'expenses': {
      const cat = s(r, 'person');
      return cat === 'إيجار' || cat === 'نقل وانتقالات' ? '5400' : '5200';
    }
    case 'advances': return '1600';
  }
  return isIn ? '4900' : '5290';
}

const L = (account, debit = 0, credit = 0, party = '') => ({ a: account, d: round(debit), c: round(credit), p: party });
const round = (x) => Math.round(x * 100) / 100;
const signed = (acc, v, debitSide, party = '') => (v >= 0 ? (debitSide ? L(acc, v, 0, party) : L(acc, 0, v, party)) : (debitSide ? L(acc, 0, -v, party) : L(acc, -v, 0, party)));

/**
 * Journal entry of one record, or null when it posts nothing.
 * @param {string} coll   source collection
 * @param {object} r      record data
 * @param {object} ctx    { avgCost: number } for material issues (average purchase price of the material)
 * @returns {{date: Date, memo: string, by: string, lines: {a,d,c,p}[]} | null}
 */
export function postingOf(coll, r, ctx = {}) {
  if (!r || dead(r)) return null;
  let date, memo, lines;
  switch (coll) {
    case 'customers':
    case 'suppliers': {
      const v = n(r, 'openingBalance');
      if (!v) return null;
      const name = s(r, 'name');
      date = OPENING;
      memo = `رصيد افتتاحي ${coll === 'customers' ? 'للعميل' : 'للمورد'} ${name}`;
      lines = coll === 'customers'
        ? [signed('1300', v, true, name), signed('3100', v, false)]
        : [signed('3100', v, true), signed('2100', v, false, name)];
      break;
    }
    case 'tickets': {
      const v = n(r, 'qty') * n(r, 'unitPrice');
      if (!v) return null;
      const name = s(r, 'customerName') || s(r, 'customer');
      date = dateOf(r, 'createdAt');
      memo = `مبيعات بون ${s(r, 'ticketNo')} - ${n(r, 'qty')} م³`;
      lines = [L('1300', v, 0, name), L('4100', 0, v)];
      break;
    }
    case 'invoices': {
      if (s(r, 'status') !== 'issued') return null;
      const v = n(r, 'receivableDelta');
      if (!v) return null;
      const name = s(r, 'customerName');
      date = dateOf(r);
      memo = `${v > 0 ? 'فاتورة' : 'إشعار دائن'} ${s(r, 'number')} (ضريبة)`;
      lines = [signed('1300', v, true, name), signed('2200', v, false)];
      break;
    }
    case 'purchases': {
      const total = n(r, 'total'), vat = n(r, 'vat');
      const net = 'net' in r ? n(r, 'net') : total - vat;
      const name = s(r, 'supplierName');
      date = dateOf(r);
      memo = `توريد ${s(r, 'materialName')} ${n(r, 'qty')} ${s(r, 'unit')} من ${name}`;
      lines = [L('1400', net), L('1500', vat), L('2100', 0, net + vat, name)];
      break;
    }
    case 'materialIssues': {
      const v = n(r, 'qty') * (ctx.avgCost || 0);
      if (!v) return null;
      const why = s(r, 'source') === 'production' ? `إنتاج بون ${s(r, 'ticketNo')}` : 'صرف يدوي';
      date = dateOf(r);
      memo = `استهلاك ${s(r, 'materialName')} ${n(r, 'qty').toFixed(2)} (${why})`;
      lines = [L('5100', v), L('1400', 0, v)];
      break;
    }
    case 'customerPayments':
    case 'supplierPayments': {
      const v = n(r, 'amount');
      const method = s(r, 'method');
      const customer = coll === 'customerPayments';
      const name = customer ? s(r, 'customerName') : s(r, 'supplierName');
      const cash = method === 'transfer' ? '1200' : method === 'cheque' ? (customer ? '1350' : '2150') : '1100';
      date = dateOf(r);
      memo = customer ? `تحصيل من العميل ${name}` : `سداد للمورد ${name}`;
      lines = customer ? [L(cash, v), L('1300', 0, v, name)] : [L('2100', v, 0, name), L(cash, 0, v)];
      break;
    }
    case 'treasury':
    case 'bankTx': {
      const ref = s(r, 'refType');
      if (ref === 'customerPayments' || ref === 'supplierPayments') return null; // posted from the payment
      const isIn = s(r, 'type') === 'in';
      const v = n(r, 'amount');
      const cash = coll === 'treasury' ? '1100' : '1200';
      const c = counter(r, isIn);
      const person = s(r, 'person');
      date = dateOf(r);
      memo = `${s(r, 'statement')}${person ? ` - ${person}` : ''}`;
      lines = isIn ? [L(cash, v), L(c, 0, v, person)] : [L(c, v, 0, person), L(cash, 0, v)];
      break;
    }
    case 'journal': {
      date = dateOf(r);
      memo = s(r, 'memo') || 'قيد يدوي';
      lines = (Array.isArray(r.lines) ? r.lines : []).map((l) => L(String(l.account ?? ''), Number(l.debit) || 0, Number(l.credit) || 0, String(l.party ?? '')));
      break;
    }
    default:
      return null;
  }
  lines = lines.filter((l) => Math.abs(l.d) > 0.0001 || Math.abs(l.c) > 0.0001);
  if (!lines.length) return null;
  return { date, memo, by: by(r), lines };
}

export const monthKey = (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}`;

/**
 * Changes to monthly account totals when a record's posting goes from `before` to `after`.
 * @returns {Map<string, Map<string, number>>} month -> field ('dr.1100' / 'cr.1100') -> increment
 */
export function totalsDelta(before, after) {
  const out = new Map();
  const add = (p, sign) => {
    if (!p) return;
    const m = monthKey(p.date);
    if (!out.has(m)) out.set(m, new Map());
    const f = out.get(m);
    for (const l of p.lines) {
      if (l.d) f.set(`dr.${l.a}`, round((f.get(`dr.${l.a}`) || 0) + sign * l.d));
      if (l.c) f.set(`cr.${l.a}`, round((f.get(`cr.${l.a}`) || 0) + sign * l.c));
    }
  };
  add(before, -1);
  add(after, 1);
  for (const [m, f] of out) {
    for (const [k, v] of f) if (Math.abs(v) < 0.005) f.delete(k);
    if (!f.size) out.delete(m);
  }
  return out;
}

export const samePosting = (a, b) => JSON.stringify(a && { ...a, date: +a.date }) === JSON.stringify(b && { ...b, date: +b.date });
