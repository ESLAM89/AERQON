// Pure Dart: reports exported by the concrete batching plant's control software (CSV / Excel / text),
// one row per batch. Columns are detected from the header (Arabic or English, any order), so the files of
// different plant programs work without setup. Each batch gets a stable key, so uploading the same file
// (or an overlapping one) twice never duplicates a batch.

import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../hr/domain/punches.dart' show parsePunchTime;

class BatchRow {
  BatchRow({
    required this.time,
    this.batchNo = '',
    this.ticketNo = '',
    this.customer = '',
    this.recipe = '',
    this.qty = 0,
    this.truck = '',
    this.driver = '',
    this.materials = const {},
  });
  final DateTime time; // real loading time from the plant
  final String batchNo, ticketNo, customer, recipe, truck, driver;
  final double qty; // m³
  final Map<String, double> materials; // material column -> quantity (kg / liter as in the file)

  /// Stable id: same batch from the same plant always gives the same key.
  String get key => md5.convert(utf8.encode('${time.toIso8601String()}|$batchNo|$ticketNo|${qty.toStringAsFixed(3)}|$recipe')).toString();

  Map<String, dynamic> toMap() => {
        'time': time,
        'batchNo': batchNo,
        'ticketNo': ticketNo,
        'customer': customer,
        'recipe': recipe,
        'qty': qty,
        'truck': truck,
        'driver': driver,
        'materials': materials,
      };
}

class BatchParse {
  BatchParse(this.rows, this.skipped, this.columns);
  final List<BatchRow> rows;
  final int skipped; // lines that looked like data but had no readable time
  final Map<String, String> columns; // what was understood: field -> header text
}

const _kDateTime = ['datetime', 'date time', 'date/time', 'batch time', 'start time', 'loading time', 'وقت التحميل', 'تاريخ ووقت', 'التاريخ والوقت'];
const _kDate = ['date', 'التاريخ', 'تاريخ'];
const _kTime = ['time', 'الوقت', 'الساعة', 'وقت', 'start', 'بداية'];
const _kBatch = ['batch no', 'batch_no', 'batchno', 'batch id', 'batch', 'رقم الباتش', 'رقم الخلطة', 'الباتش', 'رقم التشغيلة', 'تشغيلة', 'order no', 'no.', 'م'];
const _kTicket = ['ticket', 'docket', 'delivery', 'dn no', 'waybill', 'بون', 'رقم البون', 'إذن', 'اذن'];
const _kCustomer = ['customer', 'client', 'site', 'project', 'العميل', 'الموقع', 'المشروع'];
const _kRecipe = ['recipe', 'formula', 'grade', 'strength', 'product', 'mix design', 'الخلطة', 'الاجهاد', 'الإجهاد', 'الرتبة', 'نوع الخرسانة', 'المنتج', 'mix'];
const _kQty = ['m3', 'm³', 'volume', 'quantity', 'qty', 'amount', 'cbm', 'الكمية', 'م3', 'م³', 'متر', 'الحجم'];
const _kTruck = ['truck', 'vehicle', 'mixer', 'plate', 'car', 'العربية', 'العربة', 'السيارة', 'الخلاط', 'رقم السيارة'];
const _kDriver = ['driver', 'operator', 'السائق', 'سائق'];

String _norm(String s) => s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

int _find(List<String> h, List<String> keys, Set<int> used, {bool exactOnly = false}) {
  for (final exact in exactOnly ? [true] : [true, false]) {
    for (final k in keys) {
      for (var i = 0; i < h.length; i++) {
        if (used.contains(i) || h[i].isEmpty) continue;
        if (exact ? h[i] == k : (k.length >= 2 && k != 'no.' && h[i].contains(k))) return i;
      }
    }
  }
  return -1;
}

double? _num(String s) {
  final t = s.trim().replaceAll(',', '').replaceAll('٫', '.');
  if (t.isEmpty) return null;
  const ar = '٠١٢٣٤٥٦٧٨٩';
  final w = t.split('').map((c) => ar.contains(c) ? '${ar.indexOf(c)}' : c).join();
  return double.tryParse(w);
}

/// Parses the rows of a plant report. The header is the first row (within the first 20) that names
/// a time/date column and at least one other known column.
BatchParse parseBatchReport(List<List<String>> rows) {
  var hi = -1;
  List<String> h = const [];
  for (var i = 0; i < rows.length && i < 20; i++) {
    final cand = [for (final c in rows[i]) _norm(c)];
    final hasTime = _find(cand, [..._kDateTime, ..._kDate, ..._kTime], {}) >= 0;
    final others = [_kQty, _kRecipe, _kBatch, _kTicket, _kTruck].where((k) => _find(cand, k, {}) >= 0).length;
    if (hasTime && others >= 1) {
      hi = i;
      h = cand;
      break;
    }
  }
  if (hi < 0) return BatchParse(const [], 0, const {});

  final used = <int>{};
  int take(List<String> keys, {bool exactOnly = false}) {
    final i = _find(h, keys, used, exactOnly: exactOnly);
    if (i >= 0) used.add(i);
    return i;
  }

  final iDT = take(_kDateTime);
  final iDate = iDT >= 0 ? -1 : take(_kDate);
  final iTime = iDT >= 0 ? -1 : take(_kTime);
  final iTicket = take(_kTicket);
  final iBatch = take(_kBatch);
  final iCustomer = take(_kCustomer);
  final iRecipe = take(_kRecipe);
  final iQty = take(_kQty);
  final iTruck = take(_kTruck);
  final iDriver = take(_kDriver);

  final data = rows.skip(hi + 1).toList();
  // any other column that is mostly numbers is a material quantity (cement, sand, water, admixture...)
  final mats = <int>[];
  for (var c = 0; c < h.length; c++) {
    if (used.contains(c) || h[c].isEmpty) continue;
    final vals = [for (final r in data) if (c < r.length && r[c].trim().isNotEmpty) r[c]];
    if (vals.isNotEmpty && vals.where((v) => _num(v) != null).length >= vals.length * .8) mats.add(c);
  }

  String cell(List<String> r, int i) => i >= 0 && i < r.length ? r[i].trim() : '';
  final out = <BatchRow>[];
  var skipped = 0;
  for (final r in data) {
    if (r.every((c) => c.trim().isEmpty)) continue;
    final t = iDT >= 0 ? parsePunchTime(cell(r, iDT)) : parsePunchTime(cell(r, iDate), cell(r, iTime));
    if (t == null) {
      skipped++;
      continue;
    }
    out.add(BatchRow(
      time: t,
      batchNo: cell(r, iBatch),
      ticketNo: cell(r, iTicket),
      customer: cell(r, iCustomer),
      recipe: cell(r, iRecipe),
      qty: _num(cell(r, iQty)) ?? 0,
      truck: cell(r, iTruck),
      driver: cell(r, iDriver),
      materials: {
        for (final c in mats)
          if ((_num(cell(r, c)) ?? 0) != 0) rows[hi][c].trim(): _num(cell(r, c))!,
      },
    ));
  }
  String name(int i) => i >= 0 ? rows[hi][i].trim() : '';
  return BatchParse(out, skipped, {
    if (iDT >= 0) 'الوقت': name(iDT),
    if (iDate >= 0) 'التاريخ': name(iDate),
    if (iTime >= 0) 'الوقت': name(iTime),
    if (iBatch >= 0) 'رقم الباتش': name(iBatch),
    if (iTicket >= 0) 'رقم البون': name(iTicket),
    if (iCustomer >= 0) 'العميل': name(iCustomer),
    if (iRecipe >= 0) 'الخلطة': name(iRecipe),
    if (iQty >= 0) 'الكمية': name(iQty),
    if (iTruck >= 0) 'العربية': name(iTruck),
    if (iDriver >= 0) 'السائق': name(iDriver),
    if (mats.isNotEmpty) 'الخامات': mats.map(name).join('، '),
  });
}
