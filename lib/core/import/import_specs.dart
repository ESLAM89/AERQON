import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';

import '../data/defs.dart';
import '../data/entity.dart';
import '../data/entity_repo.dart';
import '../data/write_util.dart';
import 'sheet_reader.dart';

/// Kinds of value a column can hold. [ref] is a name looked up (or created) in another list.
enum IT { text, number, date, choice, ref }

class ImportField {
  const ImportField(
    this.key,
    this.label,
    this.type, {
    this.required = false,
    this.aliases = const [],
    this.choices = const {},
    this.ref,
    this.create = true,
  });
  final String key, label;
  final IT type;
  final bool required;

  /// Other header names this column goes by in people's sheets.
  final List<String> aliases;

  /// value -> words that mean it (for [IT.choice]); the value itself and its words are matched.
  final Map<String, List<String>> choices;
  final String? ref; // collection, for IT.ref
  final bool create; // IT.ref: add the name to the list when it is not there yet
}

/// A yes/no choice shown before importing (e.g. "also post cash to the treasury").
class ImportOption {
  const ImportOption(this.key, this.label, {this.help = '', this.initial = false});
  final String key, label, help;
  final bool initial;
}

/// Everything a writer needs for one row.
class ImportCtx {
  ImportCtx(this.repo, this.options, this.numbers);
  final EntityRepo repo;
  final Map<String, bool> options;
  final Map<String, double> numbers; // e.g. the treasury opening balance
  final _lists = <String, Map<String, Doc>>{};

  bool opt(String k) => options[k] ?? false;

  Future<Map<String, Doc>> _list(String c) async {
    final cached = _lists[c];
    if (cached != null) return cached;
    final snap = await repo.col(c).get();
    final m = <String, Doc>{for (final d in snap.docs) normKey('${d.data()['name'] ?? ''}'): Doc(d.id, d.data())};
    return _lists[c] = m;
  }

  /// The record called [name] in [collection]; created (with that list's defaults) when missing and [create].
  Future<Doc?> find(String collection, String name, {bool create = true}) async {
    final k = normKey(name);
    if (k.isEmpty) return null;
    final list = await _list(collection);
    final hit = list[k];
    if (hit != null || !create) return hit;
    final data = <String, dynamic>{..._defaultsOf(collection), 'name': name.trim()};
    final ref = repo.col(collection).doc();
    await softWait(ref.set(repo.stamp(data, collection)));
    return list[k] = Doc(ref.id, data);
  }
}

Map<String, dynamic> _defaultsOf(String c) => switch (c) {
  'customers' => {...customerDef.defaults, 'openingBalance': 0},
  'suppliers' => {...supplierDef.defaults, 'openingBalance': 0},
  'materials' => {'unit': '', 'stockQty': 0, 'minQty': 0},
  'employees' => {'active': true},
  _ => const <String, dynamic>{},
};

typedef RowWriter = Future<void> Function(Map<String, Object?> row, ImportCtx ctx, Map<String, dynamic> mark);

/// One kind of sheet the app can take in.
class ImportSpec {
  const ImportSpec({
    required this.key,
    required this.title,
    required this.collection,
    required this.module,
    required this.fields,
    required this.write,
    this.note = '',
    this.options = const [],
    this.numbers = const [],
    this.validate,
  });
  final String key, title, collection, module, note;
  final List<ImportField> fields;
  final List<ImportOption> options;

  /// Extra numbers asked once (key, label), e.g. the treasury opening balance.
  final List<(String, String)> numbers;
  final RowWriter write;

  /// Extra per-row check; returns an Arabic error or null.
  final String? Function(Map<String, Object?> row)? validate;

  /// Same row content -> same key, so importing a file twice adds nothing the second time.
  String rowKey(Map<String, Object?> row) {
    final parts = [
      key,
      for (final f in fields)
        switch (row[f.key]) {
          DateTime d => '${d.year}-${d.month}-${d.day}',
          final v => normKey('${v ?? ''}'),
        },
    ];
    return sha1.convert(utf8.encode(parts.join('|'))).toString().substring(0, 24);
  }
}

// --------------------------------------------------------------------------- common columns

const _date = ImportField('date', 'التاريخ', IT.date, required: true, aliases: ['تاريخ', 'اليوم', 'date', 'يوم']);
const _notes = ImportField('notes', 'ملاحظات', IT.text, aliases: ['ملاحظه', 'ملاحظات', 'notes', 'تفاصيل', 'بيان اضافي']);
const _methodChoices = {
  'cash': ['نقدي', 'نقدا', 'كاش', 'cash', 'خزينه'],
  'transfer': ['تحويل', 'بنك', 'تحويل بنكي', 'transfer', 'bank', 'انستاباي', 'instapay'],
  'cheque': ['شيك', 'cheque', 'check'],
};

/// Header words for the fields of the generic lists.
const _aliases = <String, List<String>>{
  'name': ['الاسم', 'اسم', 'name'],
  'phone': ['تليفون', 'هاتف', 'موبايل', 'رقم التليفون', 'phone', 'mobile', 'جوال'],
  'openingBalance': ['رصيد افتتاحي', 'الرصيد', 'رصيد اول المده', 'رصيد سابق', 'opening', 'balance', 'مديونيه'],
  'amount': ['المبلغ', 'مبلغ', 'القيمه', 'قيمه', 'amount', 'value', 'الاجمالي'],
  'date': ['التاريخ', 'تاريخ', 'date', 'اليوم'],
  'project': ['المشروع', 'الموقع', 'project', 'site'],
  'equipment': ['المعده', 'معده', 'العربيه', 'السياره', 'رقم العربيه', 'equipment', 'truck'],
  'employee': ['الموظف', 'العامل', 'اسم العامل', 'اسم الموظف', 'employee'],
  'liters': ['لتر', 'لترات', 'الكميه', 'liters'],
  'category': ['البند', 'النوع', 'التصنيف', 'category'],
  'description': ['البيان', 'الوصف', 'description'],
  'stockQty': ['الرصيد', 'الكميه', 'رصيد المخزن', 'qty', 'stock'],
  'unit': ['الوحده', 'unit'],
  'baseSalary': ['المرتب', 'الراتب', 'مرتب', 'salary'],
};

const _masterLists = {'customers', 'suppliers', 'materials', 'equipment', 'employees', 'bankAccounts'};

/// Import for any generic list screen (customers, suppliers, expenses, fuel...), written exactly as the add form does.
ImportSpec specFromDef(EntityDef def, String module) {
  IT typeOf(FT t) => switch (t) {
    FT.text || FT.multiline => IT.text,
    FT.number => IT.number,
    FT.date => IT.date,
    FT.choice => IT.choice,
    FT.ref => IT.ref,
  };
  final fields = [
    for (final f in def.fields)
      ImportField(
        f.key,
        f.label,
        typeOf(f.type),
        required: f.required && f.type != FT.ref,
        aliases: [f.label, ...?_aliases[f.key]],
        choices: {
          for (final o in f.options) o.$1: [o.$2],
        },
        ref: f.ref,
        create: f.ref != 'bankAccounts',
      ),
  ];
  return ImportSpec(
    key: 'list-${def.collection}',
    title: def.title,
    collection: def.collection,
    module: module,
    fields: fields,
    options: [
      if (def.hook != null)
        const ImportOption(
          'treasury',
          'سجّلها كمان كمنصرف في الخزينة',
          help: 'سيبها مقفولة لو هتستورد شيت الخزينة كمان، عشان المبلغ ما يتحسبش مرتين.',
        ),
    ],
    write: (row, ctx, mark) async {
      // a customer / supplier / item already in the list is not added twice
      if (_masterLists.contains(def.collection) && await ctx.find(def.collection, '${row['name'] ?? ''}', create: false) != null) {
        throw const DuplicateRow();
      }
      final data = <String, dynamic>{...def.defaults, ...mark};
      for (final f in def.fields) {
        final v = row[f.key];
        switch (f.type) {
          case FT.date:
            data[f.key] = Timestamp.fromDate((v as DateTime?) ?? DateTime.now());
          case FT.number:
            data[f.key] = (v as double?) ?? 0;
          case FT.ref:
            final d = v is Doc ? v : null;
            if (d != null) {
              data['${f.key}Id'] = d.id;
              data['${f.key}Name'] = d.s('name');
            }
          default:
            data[f.key] = '${v ?? ''}';
        }
      }
      await ctx.repo.add(def.collection, data, hook: ctx.opt('treasury') ? def.hook : null);
    },
  );
}

// --------------------------------------------------------------------------- treasury

final treasurySpec = ImportSpec(
  key: 'treasury',
  title: 'الخزينة',
  collection: 'treasury',
  module: 'treasury',
  note:
      'كل سطر فيه وارد أو منصرف (عمودين)، أو عمود "النوع" (وارد / منصرف) وعمود "المبلغ". '
      'لو الشيت بيبدأ من نص المدة، اكتب رصيد أول المدة تحت.',
  numbers: const [('opening', 'رصيد الخزينة في أول الشيت (اختياري)')],
  fields: const [
    _date,
    ImportField('statement', 'البيان', IT.text, aliases: ['البيان', 'بيان', 'الوصف', 'التفاصيل', 'statement', 'description']),
    ImportField('person', 'الاسم / الجهة', IT.text, aliases: ['الاسم', 'الجهه', 'اسم', 'المستفيد', 'العميل', 'المورد', 'person', 'name']),
    ImportField('in', 'وارد', IT.number, aliases: ['وارد', 'الوارد', 'مقبوضات', 'ايراد', 'داخل', 'مدين', 'in', 'debit', 'قبض']),
    ImportField('out', 'منصرف', IT.number, aliases: ['منصرف', 'المنصرف', 'مدفوعات', 'مصروف', 'خارج', 'دائن', 'out', 'credit', 'صرف']),
    ImportField(
      'type',
      'النوع (وارد / منصرف)',
      IT.choice,
      aliases: ['النوع', 'نوع الحركه', 'type'],
      choices: {
        'in': ['وارد', 'قبض', 'ايراد', 'داخل', 'in'],
        'out': ['منصرف', 'صرف', 'مصروف', 'خارج', 'out'],
      },
    ),
    ImportField('amount', 'المبلغ', IT.number, aliases: ['المبلغ', 'مبلغ', 'القيمه', 'amount']),
    _notes,
  ],
  validate: (r) {
    final inn = (r['in'] as double?) ?? 0, out = (r['out'] as double?) ?? 0;
    if (inn != 0 || out != 0) return null;
    if (r['type'] != null && ((r['amount'] as double?) ?? 0) != 0) return null;
    return 'مفيش مبلغ وارد أو منصرف';
  },
  write: (row, ctx, mark) async {
    Future<void> put(bool isIn, double amount) => ctx.repo.addTreasury(
      isIn: isIn,
      statement: '${row['statement'] ?? ''}'.trim().isEmpty ? (isIn ? 'وارد' : 'منصرف') : '${row['statement']}',
      amount: amount.abs(),
      person: '${row['person'] ?? ''}',
      notes: '${row['notes'] ?? ''}',
      date: row['date'] as DateTime?,
      extra: mark,
    );
    final inn = (row['in'] as double?) ?? 0, out = (row['out'] as double?) ?? 0;
    if (inn != 0) await put(inn > 0, inn);
    if (out != 0) await put(out < 0, out);
    if (inn == 0 && out == 0) await put(row['type'] == 'in', (row['amount'] as double?) ?? 0);
  },
);

// --------------------------------------------------------------------------- customers and suppliers

ImportSpec _paymentsSpec(bool customer) => ImportSpec(
  key: customer ? 'customerPayments' : 'supplierPayments',
  title: customer ? 'تحصيلات العملاء' : 'مدفوعات الموردين',
  collection: customer ? 'customerPayments' : 'supplierPayments',
  module: customer ? 'customers' : 'suppliers',
  note: customer
      ? 'كل سطر = مبلغ اتحصّل من عميل. العميل اللي مش موجود بيتضاف تلقائي. بيقلّل مديونية العميل.'
      : 'كل سطر = مبلغ اتدفع لمورد. المورد اللي مش موجود بيتضاف تلقائي. بيقلّل المستحق للمورد.',
  options: const [
    ImportOption('treasury', 'سجّل الدفعات النقدية في الخزينة كمان', help: 'سيبها مقفولة لو هتستورد شيت الخزينة كمان، عشان المبلغ ما يتحسبش مرتين.'),
  ],
  fields: [
    _date,
    ImportField(
      'party',
      customer ? 'العميل' : 'المورد',
      IT.ref,
      required: true,
      ref: customer ? 'customers' : 'suppliers',
      aliases: customer ? ['العميل', 'اسم العميل', 'customer', 'الاسم'] : ['المورد', 'اسم المورد', 'supplier', 'الاسم'],
    ),
    const ImportField(
      'amount',
      'المبلغ',
      IT.number,
      required: true,
      aliases: ['المبلغ', 'مبلغ', 'القيمه', 'المدفوع', 'المحصل', 'تحصيل', 'سداد', 'amount'],
    ),
    const ImportField('method', 'طريقة الدفع', IT.choice, aliases: ['طريقه الدفع', 'طريقه السداد', 'نوع الدفع', 'method'], choices: _methodChoices),
    const ImportField('reference', 'رقم الشيك / التحويل', IT.text, aliases: ['رقم الشيك', 'رقم التحويل', 'المرجع', 'reference']),
    _notes,
  ],
  write: (row, ctx, mark) async {
    final party = row['party'] as Doc;
    await ctx.repo.addPayment(
      customer: customer,
      partyId: party.id,
      partyName: party.s('name'),
      amount: (row['amount'] as double?) ?? 0,
      method: (row['method'] as String?) ?? 'cash',
      date: (row['date'] as DateTime?) ?? DateTime.now(),
      notes: '${row['notes'] ?? ''}',
      reference: '${row['reference'] ?? ''}',
      toTreasury: ctx.opt('treasury'),
      extra: mark,
    );
  },
);

final customerPaymentsSpec = _paymentsSpec(true);
final supplierPaymentsSpec = _paymentsSpec(false);

/// Supply receipts: raise what the company owes the supplier and the stock of the material.
final purchasesSpec = ImportSpec(
  key: 'purchases',
  title: 'التوريدات (مشتريات الخامات)',
  collection: 'purchases',
  module: 'warehouse',
  note: 'كل سطر = توريد خامة من مورد. بيزوّد المستحق للمورد، ورصيد الخامة في المخزن لو اخترت ده.',
  options: const [
    ImportOption('stock', 'زوّد رصيد المخزن بالكميات', initial: true, help: 'اقفلها لو كتبت رصيد المخزن الحالي بإيدك بعد التوريدات دي.'),
  ],
  fields: const [
    _date,
    ImportField('supplier', 'المورد', IT.ref, required: true, ref: 'suppliers', aliases: ['المورد', 'اسم المورد', 'supplier']),
    ImportField('material', 'الخامة', IT.ref, required: true, ref: 'materials', aliases: ['الخامه', 'الصنف', 'الماده', 'النوع', 'material', 'item']),
    ImportField('qty', 'الكمية', IT.number, required: true, aliases: ['الكميه', 'كميه', 'الوزن', 'طن', 'qty', 'quantity']),
    ImportField('unitPrice', 'سعر الوحدة', IT.number, aliases: ['السعر', 'سعر الوحده', 'سعر الطن', 'price', 'unit price']),
    ImportField('total', 'الإجمالي', IT.number, aliases: ['الاجمالي', 'القيمه', 'المبلغ', 'total', 'amount']),
    ImportField('invoiceNo', 'رقم الفاتورة / البون', IT.text, aliases: ['رقم الفاتوره', 'رقم البون', 'رقم الكارته', 'invoice']),
    ImportField('truckNo', 'رقم العربية', IT.text, aliases: ['رقم العربيه', 'العربيه', 'السياره', 'truck']),
    _notes,
  ],
  validate: (r) => ((r['unitPrice'] as double?) ?? 0) == 0 && ((r['total'] as double?) ?? 0) == 0 ? 'مفيش سعر ولا إجمالي' : null,
  write: (row, ctx, mark) async {
    final qty = (row['qty'] as double?) ?? 0;
    var price = (row['unitPrice'] as double?) ?? 0;
    if (price == 0 && qty != 0) price = ((row['total'] as double?) ?? 0) / qty;
    await ctx.repo.addPurchase(
      supplier: row['supplier'] as Doc,
      material: row['material'] as Doc,
      qty: qty,
      unitPrice: price,
      date: (row['date'] as DateTime?) ?? DateTime.now(),
      supplierInvoiceNo: '${row['invoiceNo'] ?? ''}',
      toStock: ctx.opt('stock'),
      extra: {...mark, 'truckNo': '${row['truckNo'] ?? ''}', 'notes': '${row['notes'] ?? ''}'},
    );
  },
);

/// Materials used (consumption sheets).
final issuesSpec = ImportSpec(
  key: 'materialIssues',
  title: 'الاستهلاكات (صرف الخامات)',
  collection: 'materialIssues',
  module: 'warehouse',
  note: 'كل سطر = كمية خامة اتصرفت أو اتستهلكت.',
  options: const [
    ImportOption('stock', 'اخصم الكميات من رصيد المخزن', initial: true, help: 'اقفلها لو كتبت رصيد المخزن الحالي بإيدك بعد الاستهلاكات دي.'),
  ],
  fields: const [
    _date,
    ImportField('material', 'الخامة', IT.ref, required: true, ref: 'materials', aliases: ['الخامه', 'الصنف', 'الماده', 'material', 'item']),
    ImportField('qty', 'الكمية', IT.number, required: true, aliases: ['الكميه', 'كميه', 'المستهلك', 'المنصرف', 'qty', 'quantity']),
    ImportField('note', 'البيان', IT.text, aliases: ['البيان', 'ملاحظات', 'الغرض', 'note']),
  ],
  write: (row, ctx, mark) async {
    final m = row['material'] as Doc;
    final qty = (row['qty'] as double?) ?? 0;
    final b = FirebaseFirestore.instance.batch();
    b.set(
      ctx.repo.col('materialIssues').doc(),
      ctx.repo.stamp({
        ...mark,
        'materialId': m.id,
        'materialName': m.s('name'),
        'qty': qty,
        'note': '${row['note'] ?? ''}',
        'source': 'import',
        'date': Timestamp.fromDate((row['date'] as DateTime?) ?? DateTime.now()),
      }, 'materialIssues'),
    );
    if (ctx.opt('stock')) b.update(ctx.repo.col('materials').doc(m.id), {'stockQty': FieldValue.increment(-qty)});
    await softWait(b.commit());
  },
);

// --------------------------------------------------------------------------- production

/// Delivery tickets from the production sheets. A ticket number already in the app is skipped.
final ticketsSpec = ImportSpec(
  key: 'tickets',
  title: 'الإنتاجية (بونات التوصيل)',
  collection: 'tickets',
  module: 'execution',
  note:
      'كل سطر = بون (نقلة خرسانة). العميل اللي مش موجود بيتضاف، وكمية × سعر المتر بتتضاف لمبيعات العميل. '
      'البون اللي رقمه متسجل قبل كده بيتساب.',
  fields: const [
    _date,
    ImportField('ticketNo', 'رقم البون', IT.text, aliases: ['رقم البون', 'البون', 'رقم التذكره', 'رقم الاذن', 'ticket']),
    ImportField('customer', 'العميل', IT.ref, required: true, ref: 'customers', aliases: ['العميل', 'اسم العميل', 'customer']),
    ImportField('qty', 'الكمية م³', IT.number, required: true, aliases: ['الكميه', 'كميه', 'م3', 'متر', 'الامتار', 'qty', 'm3']),
    ImportField('unitPrice', 'سعر المتر', IT.number, aliases: ['سعر المتر', 'السعر', 'سعر', 'price']),
    ImportField('site', 'الموقع', IT.text, aliases: ['الموقع', 'المشروع', 'العنوان', 'site']),
    ImportField('strength', 'الإجهاد / النوع', IT.text, aliases: ['الاجهاد', 'النوع', 'نوع الخرسانه', 'الخرسانه', 'strength', 'grade']),
    ImportField('driverName', 'السائق', IT.text, aliases: ['السائق', 'اسم السائق', 'driver']),
    ImportField('truckNo', 'رقم العربية', IT.text, aliases: ['رقم العربيه', 'العربيه', 'الخلاطه', 'رقم الخلاطه', 'truck']),
    ImportField(
      'method',
      'طريقة الصب',
      IT.choice,
      aliases: ['طريقه الصب', 'الصب', 'method'],
      choices: {
        'pump': ['مضخه', 'طرمبه', 'بمب', 'pump'],
        'chute': ['مزراب', 'مباشر', 'chute'],
        'crane': ['ونش', 'قادوس', 'crane'],
        'dumper': ['قلاب', 'dumper'],
        'manual': ['يدوي', 'manual'],
      },
    ),
  ],
  write: (row, ctx, mark) async {
    final repo = ctx.repo;
    final no = '${row['ticketNo'] ?? ''}'.trim();
    final tickets = repo.col('tickets');
    final norm = no.toUpperCase().replaceAll(RegExp(r'\s+'), '').replaceAll(RegExp(r'[/\\.#\[\]]'), '-');
    final ref = no.isEmpty ? tickets.doc() : tickets.doc('T_${repo.branch?.id ?? 'main'}_$norm');
    if (no.isNotEmpty) {
      final old = await ref.get();
      if (old.exists) throw const DuplicateRow();
    }
    final c = row['customer'] as Doc;
    final qty = (row['qty'] as double?) ?? 0;
    final price = (row['unitPrice'] as double?) ?? 0;
    final b = FirebaseFirestore.instance.batch();
    b.set(ref, {
      ...mark,
      'ticketNo': no,
      'pourId': '',
      'customerId': c.id,
      'customerName': c.s('name'),
      'site': '${row['site'] ?? ''}',
      'strength': parseAmount('${row['strength'] ?? ''}') ?? 0,
      'strengthText': '${row['strength'] ?? ''}',
      'method': (row['method'] as String?) ?? 'pump',
      'driverName': '${row['driverName'] ?? ''}',
      'truckNo': '${row['truckNo'] ?? ''}',
      'qty': qty,
      'unitPrice': price,
      'prevQty': 0,
      'totalDelivered': qty,
      'status': 'delivered',
      if (repo.branch != null) 'branchId': repo.branch!.id,
      if (repo.branch != null) 'branchName': repo.branch!.name,
      // the production lists are read by creation time, so an imported ticket keeps its own day
      'createdAt': Timestamp.fromDate((row['date'] as DateTime?) ?? DateTime.now()),
      'createdBy': repo.uid,
    });
    if (price > 0) b.update(repo.col('customers').doc(c.id), {'totalSales': FieldValue.increment(qty * price)});
    await softWait(b.commit());
  },
);

/// Thrown by a writer when the row is already in the app.
class DuplicateRow implements Exception {
  const DuplicateRow();
}

/// Sheets that are not a plain list screen, for the import hub.
List<ImportSpec> get kMovementSpecs => [treasurySpec, customerPaymentsSpec, supplierPaymentsSpec, purchasesSpec, issuesSpec, ticketsSpec];

/// The generic list screens, with the module that guards them.
List<ImportSpec> get kListSpecs => [
  specFromDef(customerDef, 'customers'),
  specFromDef(supplierDef, 'suppliers'),
  specFromDef(materialDef, 'warehouse'),
  specFromDef(equipmentDef, 'equipment'),
  specFromDef(fuelDef, 'equipment'),
  specFromDef(maintDef, 'equipment'),
  specFromDef(employeeDef, 'hr'),
  specFromDef(advanceDef, 'hr'),
  specFromDef(adjustmentDef, 'hr'),
  specFromDef(expenseDef, 'expenses'),
  specFromDef(chequeDef, 'cheques'),
  specFromDef(pumpBookingDef, 'pumps'),
  specFromDef(mixDesignDef, 'lab'),
  specFromDef(concreteTestDef, 'lab'),
];
