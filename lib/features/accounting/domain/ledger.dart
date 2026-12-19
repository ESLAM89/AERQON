// Double-entry accounting derived from the app's records.
// Every financial record (treasury, bank, sales tickets, purchases, payments, stock issues, salaries...)
// becomes a balanced journal entry (اليومية الأمريكية). From the journal: general ledger per account,
// trial balance, income statement and balance sheet. Pure Dart, no Firebase, so it can be tested.

enum AccType { asset, liability, equity, revenue, expense }

class Account {
  const Account(this.code, this.name, this.type);
  final String code, name;
  final AccType type;

  /// assets and expenses grow on the debit side, the rest on the credit side
  bool get debitNature => type == AccType.asset || type == AccType.expense;
}

const kAccounts = <Account>[
  Account('1100', 'الخزينة (النقدية)', AccType.asset),
  Account('1200', 'البنوك', AccType.asset),
  Account('1300', 'العملاء', AccType.asset),
  Account('1350', 'أوراق قبض (شيكات تحت التحصيل)', AccType.asset),
  Account('1400', 'المخزون (الخامات)', AccType.asset),
  Account('1500', 'ضريبة القيمة المضافة - مدخلات', AccType.asset),
  Account('1600', 'سلف العاملين', AccType.asset),
  Account('1700', 'الأصول الثابتة', AccType.asset),
  Account('1900', 'حساب وسيط (تحويلات بين الخزينة والبنوك)', AccType.asset),
  Account('2100', 'الموردين', AccType.liability),
  Account('2150', 'أوراق دفع (شيكات صادرة)', AccType.liability),
  Account('2200', 'ضريبة القيمة المضافة - مخرجات', AccType.liability),
  Account('2300', 'قروض ودائنون آخرون', AccType.liability),
  Account('3100', 'رأس المال والأرصدة الافتتاحية', AccType.equity),
  Account('3200', 'جاري الشركاء / المسحوبات', AccType.equity),
  Account('4100', 'مبيعات الخرسانة', AccType.revenue),
  Account('4900', 'إيرادات أخرى', AccType.revenue),
  Account('5100', 'تكلفة الخامات المستهلكة', AccType.expense),
  Account('5200', 'مصروفات عمومية وإدارية', AccType.expense),
  Account('5210', 'وقود', AccType.expense),
  Account('5220', 'صيانة', AccType.expense),
  Account('5300', 'أجور ومرتبات', AccType.expense),
  Account('5400', 'إيجارات ونقل', AccType.expense),
  Account('5290', 'مصروفات متنوعة', AccType.expense),
];

Account accountOf(String code) =>
    kAccounts.firstWhere((a) => a.code == code, orElse: () => Account(code, 'حساب $code', AccType.expense));

/// Accounts a cash movement in the treasury can be booked against (the user picks one when adding a movement).
const kTreasuryInAccounts = ['4900', '3100', '1300', '2300', '1600', '3200'];
const kTreasuryOutAccounts = ['5200', '5290', '5210', '5220', '5300', '5400', '1700', '1600', '2100', '3200', '2300', '1400'];

class JLine {
  const JLine(this.account, {this.debit = 0, this.credit = 0, this.party = ''});
  final String account;
  final double debit, credit;
  final String party; // customer / supplier / employee name, for the ledger detail
}

class JEntry {
  JEntry(this.date, this.memo, this.source, this.lines, {this.sourceId = '', this.by = ''});
  final DateTime date;
  final String memo;
  final String source; // collection the entry was derived from ('journal' for manual entries)
  final String sourceId;
  final String by; // who created the underlying record
  final List<JLine> lines;

  double get debit => lines.fold(0.0, (a, l) => a + l.debit);
  double get credit => lines.fold(0.0, (a, l) => a + l.credit);
  bool get balanced => (debit - credit).abs() < 0.005;
}

typedef Rec = Map<String, dynamic>;

double _n(Rec r, String k) {
  final v = r[k];
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v) ?? 0;
  return 0;
}

String _s(Rec r, String k) => (r[k] as Object?)?.toString() ?? '';

DateTime? _d(Rec r, String k) {
  final v = r[k];
  if (v == null) return null;
  if (v is DateTime) return v;
  if (v is String) return DateTime.tryParse(v);
  try {
    return (v as dynamic).toDate() as DateTime; // Firestore Timestamp
  } catch (_) {
    return null;
  }
}

DateTime _date(Rec r, [String k = 'date']) => _d(r, k) ?? _d(r, 'createdAt') ?? DateTime(2000);

bool _dead(Rec r) => r['voided'] == true || _s(r, 'status') == 'cancelled' || _s(r, 'status') == 'void';

String _by(Rec r) => _s(r, 'createdByName').isNotEmpty ? _s(r, 'createdByName') : _s(r, 'byName');

/// All the station's records, each as its data map with its id under '_id'.
class AccSources {
  AccSources({
    this.treasury = const [],
    this.bankTx = const [],
    this.tickets = const [],
    this.purchases = const [],
    this.invoices = const [],
    this.customerPayments = const [],
    this.supplierPayments = const [],
    this.materialIssues = const [],
    this.customers = const [],
    this.suppliers = const [],
    this.manual = const [],
    this.treasuryOpening = 0,
  });
  final List<Rec> treasury, bankTx, tickets, purchases, invoices, customerPayments, supplierPayments, materialIssues;
  final List<Rec> customers, suppliers, manual;
  final double treasuryOpening;
}

/// Counter account of a treasury / bank movement that is not a customer or supplier payment.
String _counter(Rec r, bool isIn) {
  final chosen = _s(r, 'account');
  if (chosen.isNotEmpty) return chosen;
  switch (_s(r, 'refType')) {
    case 'transfer':
      return '1900';
    case 'salaryPayments':
      return '5300';
    case 'cheques':
      return isIn ? '1350' : '2150';
    case 'fuel':
      return '5210';
    case 'maintenance':
      return '5220';
    case 'expenses':
      final cat = _s(r, 'person');
      if (cat == 'إيجار' || cat == 'نقل وانتقالات') return '5400';
      return '5200';
    case 'advances':
      return '1600';
  }
  return isIn ? '4900' : '5290';
}

/// Weighted average purchase price per material (net of VAT), used to cost what production consumed.
Map<String, double> avgMaterialPrice(List<Rec> purchases) {
  final qty = <String, double>{}, val = <String, double>{};
  for (final p in purchases) {
    if (_dead(p)) continue;
    final id = _s(p, 'materialId');
    final q = _n(p, 'qty');
    if (id.isEmpty || q <= 0) continue;
    qty[id] = (qty[id] ?? 0) + q;
    val[id] = (val[id] ?? 0) + (p.containsKey('net') ? _n(p, 'net') : q * _n(p, 'unitPrice'));
  }
  return {for (final k in qty.keys) k: val[k]! / qty[k]!};
}

List<JEntry> buildJournal(AccSources s) {
  final out = <JEntry>[];
  void add(DateTime d, String memo, String src, Rec r, List<JLine> lines) {
    final ls = lines.where((l) => l.debit.abs() > 0.0001 || l.credit.abs() > 0.0001).toList();
    if (ls.isEmpty) return;
    out.add(JEntry(d, memo, src, ls, sourceId: _s(r, '_id'), by: _by(r)));
  }

  // opening balances
  final opening = DateTime(2000);
  if (s.treasuryOpening != 0) {
    add(opening, 'رصيد افتتاحي للخزينة', 'meta', const {}, [
      JLine('1100', debit: s.treasuryOpening > 0 ? s.treasuryOpening : 0, credit: s.treasuryOpening < 0 ? -s.treasuryOpening : 0),
      JLine('3100', credit: s.treasuryOpening > 0 ? s.treasuryOpening : 0, debit: s.treasuryOpening < 0 ? -s.treasuryOpening : 0),
    ]);
  }
  for (final c in s.customers) {
    final v = _n(c, 'openingBalance');
    if (v == 0) continue;
    final name = _s(c, 'name');
    add(opening, 'رصيد افتتاحي للعميل $name', 'customers', c, [
      JLine('1300', debit: v > 0 ? v : 0, credit: v < 0 ? -v : 0, party: name),
      JLine('3100', credit: v > 0 ? v : 0, debit: v < 0 ? -v : 0),
    ]);
  }
  for (final c in s.suppliers) {
    final v = _n(c, 'openingBalance');
    if (v == 0) continue;
    final name = _s(c, 'name');
    add(opening, 'رصيد افتتاحي للمورد $name', 'suppliers', c, [
      JLine('3100', debit: v > 0 ? v : 0, credit: v < 0 ? -v : 0),
      JLine('2100', credit: v > 0 ? v : 0, debit: v < 0 ? -v : 0, party: name),
    ]);
  }

  // sales: delivered concrete (tickets) on the customer's account
  for (final t in s.tickets) {
    if (_dead(t)) continue;
    final v = _n(t, 'qty') * _n(t, 'unitPrice');
    if (v == 0) continue;
    final name = _s(t, 'customerName').isNotEmpty ? _s(t, 'customerName') : _s(t, 'customer');
    add(_date(t, 'createdAt'), 'مبيعات بون ${_s(t, 'ticketNo')} - ${_n(t, 'qty')} م³', 'tickets', t, [
      JLine('1300', debit: v, party: name),
      JLine('4100', credit: v),
    ]);
  }
  // issued tax invoices: the part not already billed through tickets (taxes)
  for (final i in s.invoices) {
    if (_s(i, 'status') != 'issued') continue;
    final v = _n(i, 'receivableDelta');
    if (v == 0) continue;
    final name = _s(i, 'customerName');
    add(_date(i), '${v > 0 ? 'فاتورة' : 'إشعار دائن'} ${_s(i, 'number')} (ضريبة)', 'invoices', i, [
      JLine('1300', debit: v > 0 ? v : 0, credit: v < 0 ? -v : 0, party: name),
      JLine('2200', credit: v > 0 ? v : 0, debit: v < 0 ? -v : 0),
    ]);
  }
  // purchases: stock in, VAT, supplier balance
  for (final p in s.purchases) {
    if (_dead(p)) continue;
    final total = _n(p, 'total');
    final vat = _n(p, 'vat');
    final net = p.containsKey('net') ? _n(p, 'net') : total - vat;
    final name = _s(p, 'supplierName');
    add(_date(p), 'توريد ${_s(p, 'materialName')} ${_n(p, 'qty')} ${_s(p, 'unit')} من $name', 'purchases', p, [
      JLine('1400', debit: net),
      JLine('1500', debit: vat),
      JLine('2100', credit: net + vat, party: name),
    ]);
  }
  // consumption: stock out at the average purchase price
  final avg = avgMaterialPrice(s.purchases);
  for (final m in s.materialIssues) {
    if (_dead(m)) continue;
    final v = _n(m, 'qty') * (avg[_s(m, 'materialId')] ?? 0);
    if (v == 0) continue;
    final why = _s(m, 'source') == 'production' ? 'إنتاج بون ${_s(m, 'ticketNo')}' : 'صرف يدوي';
    add(_date(m), 'استهلاك ${_s(m, 'materialName')} ${_n(m, 'qty').toStringAsFixed(2)} ($why)', 'materialIssues', m, [
      JLine('5100', debit: v),
      JLine('1400', credit: v),
    ]);
  }
  // customer receipts and supplier payments (cash, transfer or cheque)
  String cashSide(Rec p) => switch (_s(p, 'method')) { 'transfer' => '1200', 'cheque' => '', _ => '1100' };
  for (final p in s.customerPayments) {
    if (_dead(p)) continue;
    final v = _n(p, 'amount');
    final name = _s(p, 'customerName');
    final side = cashSide(p).isEmpty ? '1350' : cashSide(p);
    add(_date(p), 'تحصيل من العميل $name', 'customerPayments', p, [JLine(side, debit: v), JLine('1300', credit: v, party: name)]);
  }
  for (final p in s.supplierPayments) {
    if (_dead(p)) continue;
    final v = _n(p, 'amount');
    final name = _s(p, 'supplierName');
    final side = cashSide(p).isEmpty ? '2150' : cashSide(p);
    add(_date(p), 'سداد للمورد $name', 'supplierPayments', p, [JLine('2100', debit: v, party: name), JLine(side, credit: v)]);
  }
  // every other cash movement in the treasury / banks
  void cash(List<Rec> list, String cashAcc, String src) {
    for (final r in list) {
      if (_dead(r)) continue;
      final ref = _s(r, 'refType');
      if (ref == 'customerPayments' || ref == 'supplierPayments') continue; // posted from the payment itself
      final isIn = _s(r, 'type') == 'in';
      final v = _n(r, 'amount');
      final c = _counter(r, isIn);
      final person = _s(r, 'person');
      final memo = '${_s(r, 'statement')}${person.isEmpty ? '' : ' - $person'}';
      add(_date(r), memo, src, r, isIn ? [JLine(cashAcc, debit: v), JLine(c, credit: v, party: person)] : [JLine(c, debit: v, party: person), JLine(cashAcc, credit: v)]);
    }
  }

  cash(s.treasury, '1100', 'treasury');
  cash(s.bankTx, '1200', 'bankTx');

  // manual entries (opening balances, depreciation, corrections...)
  for (final j in s.manual) {
    if (_dead(j)) continue;
    final lines = [
      for (final l in (j['lines'] as List? ?? const []))
        if (l is Map)
          JLine('${l['account'] ?? ''}',
              debit: (l['debit'] as num?)?.toDouble() ?? 0, credit: (l['credit'] as num?)?.toDouble() ?? 0, party: '${l['party'] ?? ''}'),
    ];
    add(_date(j), _s(j, 'memo').isEmpty ? 'قيد يدوي' : _s(j, 'memo'), 'journal', j, lines);
  }

  out.sort((a, b) => a.date.compareTo(b.date));
  return out;
}

// ---------------------------------------------------------------- reports

class LedgerLine {
  LedgerLine(this.entry, this.debit, this.credit, this.balance, this.party);
  final JEntry entry;
  final double debit, credit, balance;
  final String party;
}

class AccountLedger {
  AccountLedger(this.account, this.opening, this.lines);
  final Account account;
  final double opening; // balance before the period, on the account's natural side
  final List<LedgerLine> lines;
  double get debit => lines.fold(0.0, (a, l) => a + l.debit);
  double get credit => lines.fold(0.0, (a, l) => a + l.credit);
  double get closing => lines.isEmpty ? opening : lines.last.balance;
}

bool _inRange(DateTime d, DateTime? from, DateTime? to) => (from == null || !d.isBefore(from)) && (to == null || d.isBefore(to));

/// Signed balance on the account's natural side (debit - credit for assets/expenses, credit - debit otherwise).
double _natural(Account a, double dr, double cr) => a.debitNature ? dr - cr : cr - dr;

/// General ledger of one account (دفتر الأستاذ) for [from, to).
AccountLedger ledgerOf(List<JEntry> journal, String code, {DateTime? from, DateTime? to}) {
  final acc = accountOf(code);
  var opening = 0.0;
  final lines = <LedgerLine>[];
  var run = 0.0;
  var started = false;
  for (final e in journal) {
    for (final l in e.lines) {
      if (l.account != code) continue;
      if (from != null && e.date.isBefore(from)) {
        opening += _natural(acc, l.debit, l.credit);
        continue;
      }
      if (!_inRange(e.date, from, to)) continue;
      if (!started) {
        run = opening;
        started = true;
      }
      run += _natural(acc, l.debit, l.credit);
      lines.add(LedgerLine(e, l.debit, l.credit, run, l.party));
    }
  }
  return AccountLedger(acc, opening, lines);
}

class TrialRow {
  TrialRow(this.account, this.openDr, this.openCr, this.dr, this.cr);
  final Account account;
  final double openDr, openCr; // opening balance split by side
  final double dr, cr; // movements in the period
  double get net => openDr - openCr + dr - cr; // debit positive
  double get closeDr => net > 0 ? net : 0;
  double get closeCr => net < 0 ? -net : 0;
}

/// Trial balance (ميزان المراجعة): opening, movements and closing balance of every account for [from, to).
List<TrialRow> trialBalance(List<JEntry> journal, {DateTime? from, DateTime? to}) {
  final od = <String, double>{}, oc = <String, double>{}, d = <String, double>{}, c = <String, double>{};
  for (final e in journal) {
    if (to != null && !e.date.isBefore(to)) continue;
    final before = from != null && e.date.isBefore(from);
    for (final l in e.lines) {
      final dm = before ? od : d, cm = before ? oc : c;
      dm[l.account] = (dm[l.account] ?? 0) + l.debit;
      cm[l.account] = (cm[l.account] ?? 0) + l.credit;
    }
  }
  final codes = {...od.keys, ...oc.keys, ...d.keys, ...c.keys}.toList()..sort();
  return [
    for (final k in codes)
      () {
        final net = (od[k] ?? 0) - (oc[k] ?? 0);
        return TrialRow(accountOf(k), net > 0 ? net : 0, net < 0 ? -net : 0, d[k] ?? 0, c[k] ?? 0);
      }(),
  ];
}

class IncomeStatement {
  IncomeStatement(this.revenues, this.expenses);
  final Map<Account, double> revenues, expenses;
  double get totalRevenue => revenues.values.fold(0.0, (a, b) => a + b);
  double get cogs => expenses.entries.where((e) => e.key.code == '5100').fold(0.0, (a, e) => a + e.value);
  double get grossProfit => totalRevenue - cogs;
  double get totalExpenses => expenses.values.fold(0.0, (a, b) => a + b);
  double get netProfit => totalRevenue - totalExpenses;
}

/// Income statement (قائمة الدخل / الأرباح والخسائر) for [from, to).
IncomeStatement incomeStatement(List<JEntry> journal, {DateTime? from, DateTime? to}) {
  final rev = <Account, double>{}, exp = <Account, double>{};
  final byCode = <String, double>{};
  for (final e in journal) {
    if (!_inRange(e.date, from, to)) continue;
    for (final l in e.lines) {
      byCode[l.account] = (byCode[l.account] ?? 0) + l.debit - l.credit;
    }
  }
  for (final k in byCode.keys.toList()..sort()) {
    final a = accountOf(k);
    if (a.type == AccType.revenue) rev[a] = -byCode[k]!;
    if (a.type == AccType.expense) exp[a] = byCode[k]!;
  }
  return IncomeStatement(rev, exp);
}

class BalanceSheet {
  BalanceSheet(this.assets, this.liabilities, this.equity, this.retained);
  final Map<Account, double> assets, liabilities, equity;
  final double retained; // accumulated profit (or loss) up to the date
  double get totalAssets => assets.values.fold(0.0, (a, b) => a + b);
  double get totalLiabilities => liabilities.values.fold(0.0, (a, b) => a + b);
  double get totalEquity => equity.values.fold(0.0, (a, b) => a + b) + retained;
  bool get balanced => (totalAssets - totalLiabilities - totalEquity).abs() < 0.01;
}

/// Balance sheet (الميزانية العمومية / المركز المالي) as of the start of [asOf] (entries before it).
BalanceSheet balanceSheet(List<JEntry> journal, {DateTime? asOf}) {
  final tb = trialBalance(journal, to: asOf);
  final a = <Account, double>{}, l = <Account, double>{}, q = <Account, double>{};
  var retained = 0.0;
  for (final r in tb) {
    switch (r.account.type) {
      case AccType.asset:
        a[r.account] = r.net;
      case AccType.liability:
        l[r.account] = -r.net;
      case AccType.equity:
        q[r.account] = -r.net;
      case AccType.revenue:
      case AccType.expense:
        retained -= r.net;
    }
  }
  return BalanceSheet(a, l, q, retained);
}
