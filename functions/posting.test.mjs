// Same scenario as the accounting test in test_dart/erp_tests.dart: server and app must agree.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { postingOf, totalsDelta, monthKey, samePosting } from './posting.js';

const d1 = new Date(2026, 10, 5), d2 = new Date(2026, 11, 2);
const records = [
  ['customers', { name: 'أحمد', openingBalance: 2000 }],
  ['suppliers', { name: 'أسمنت', openingBalance: 1000 }],
  ['purchases', { supplierName: 'أسمنت', materialId: 'cem', qty: 10, unitPrice: 100, net: 1000, vat: 140, total: 1140, date: d1 }],
  ['tickets', { ticketNo: '1', customerName: 'أحمد', qty: 8, unitPrice: 500, createdAt: d2 }],
  ['materialIssues', { materialId: 'cem', qty: 4, source: 'production', date: d2 }],
  ['customerPayments', { customerName: 'أحمد', amount: 3000, method: 'cash', date: d2 }],
  ['supplierPayments', { supplierName: 'أسمنت', amount: 500, method: 'cheque', date: d2 }],
  ['treasury', { type: 'in', amount: 3000, refType: 'customerPayments', date: d2 }],
  ['treasury', { type: 'out', amount: 700, statement: 'سولار', refType: 'fuel', date: d2 }],
  ['treasury', { type: 'out', amount: 2000, refType: 'transfer', date: d2 }],
  ['treasury', { type: 'out', amount: 50, voided: true, date: d2 }],
  ['treasury', { type: 'out', amount: 300, account: '5400', date: d2 }],
  ['bankTx', { type: 'in', amount: 2000, refType: 'transfer', date: d2 }],
  ['journal', { memo: 'إهلاك', date: d2, lines: [{ account: '5290', debit: 100 }, { account: '1700', credit: 100 }] }],
];

// treasury opening 10000 is a manual entry on the server side
records.unshift(['journal', { memo: 'رصيد افتتاحي للخزينة', date: new Date(2000, 0, 1), lines: [{ account: '1100', debit: 10000 }, { account: '3100', credit: 10000 }] }]);

function totals() {
  const acc = new Map(); // account -> debit - credit
  const months = new Map();
  for (const [coll, r] of records) {
    const p = postingOf(coll, r, { avgCost: 100 });
    if (!p) continue;
    const dr = p.lines.reduce((a, l) => a + l.d, 0), cr = p.lines.reduce((a, l) => a + l.c, 0);
    assert.ok(Math.abs(dr - cr) < 0.005, `unbalanced ${coll}`);
    for (const [m, f] of totalsDelta(null, p)) {
      months.set(m, (months.get(m) || 0) + 1);
      for (const [k, v] of f) {
        const [side, a] = k.split('.');
        acc.set(a, (acc.get(a) || 0) + (side === 'dr' ? v : -v));
      }
    }
  }
  return { acc, months };
}

test('every posting balances and the totals match the app', () => {
  const { acc } = totals();
  const bal = (a) => Math.round((acc.get(a) || 0) * 100) / 100;
  assert.equal(bal('1100'), 10000); // 10000 + 3000 - 700 - 2000 - 300
  assert.equal(bal('1900'), 0); // transfer clearing
  assert.equal(bal('1300'), 3000); // 2000 + 4000 - 3000
  assert.equal(bal('2100'), -1640); // credit 1000 + 1140 - 500
  assert.equal(bal('1400'), 600); // 1000 - 4 x 100
  const revenue = -(bal('4100') + bal('4900'));
  const expenses = ['5100', '5200', '5210', '5220', '5290', '5300', '5400'].reduce((a, k) => a + bal(k), 0);
  assert.equal(revenue - expenses, 2500);
  const all = [...acc.values()].reduce((a, b) => a + b, 0);
  assert.ok(Math.abs(all) < 0.01, 'trial balance must balance');
});

test('payments in the treasury are not posted twice; voided rows post nothing', () => {
  assert.equal(postingOf('treasury', { type: 'in', amount: 1, refType: 'customerPayments' }), null);
  assert.equal(postingOf('treasury', { type: 'out', amount: 1, voided: true }), null);
});

test('editing a record moves only the difference; moving its date moves it between months', () => {
  const a = postingOf('treasury', { type: 'out', amount: 700, refType: 'fuel', date: d2 });
  const b = postingOf('treasury', { type: 'out', amount: 650, refType: 'fuel', date: d2 });
  const delta = totalsDelta(a, b).get(monthKey(d2));
  assert.equal(delta.get('dr.5210'), -50);
  assert.equal(delta.get('cr.1100'), -50);
  const c = postingOf('treasury', { type: 'out', amount: 700, refType: 'fuel', date: d1 });
  const moved = totalsDelta(a, c);
  assert.equal(moved.get(monthKey(d2)).get('dr.5210'), -700);
  assert.equal(moved.get(monthKey(d1)).get('dr.5210'), 700);
  assert.ok(samePosting(a, postingOf('treasury', { type: 'out', amount: 700, refType: 'fuel', date: d2 })));
  assert.equal(totalsDelta(a, null).get(monthKey(d2)).get('cr.1100'), -700); // deleted / voided
});

test('cheques: customer cheque to notes receivable, supplier cheque to notes payable', () => {
  const c = postingOf('customerPayments', { customerName: 'x', amount: 10, method: 'cheque', date: d2 });
  assert.deepEqual(c.lines.map((l) => l.a), ['1350', '1300']);
  const s = postingOf('supplierPayments', { supplierName: 'y', amount: 10, method: 'cheque', date: d2 });
  assert.deepEqual(s.lines.map((l) => l.a), ['2100', '2150']);
});
