import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:excel/excel.dart' as xl;

import '../export/export_table.dart' show parseCsv;

/// Every sheet of an Excel workbook (or the single table of a CSV file) as rows of text.
/// Dates come out as yyyy-mm-dd so [parseDate] reads them back without ambiguity.
Map<String, List<List<String>>> readSheets(String fileName, List<int> bytes) {
  final ext = fileName.split('.').last.toLowerCase();
  if (ext == 'csv' || ext == 'txt') {
    return {'الملف': parseCsv(utf8.decode(bytes, allowMalformed: true))};
  }
  xl.Excel book;
  try {
    book = xl.Excel.decodeBytes(bytes);
  } catch (_) {
    // Files saved by some Excel versions / Google Sheets / accounting programs list built-in number
    // formats (id < 164) as custom ones, which the reader refuses. Drop those entries and retry.
    book = xl.Excel.decodeBytes(fixBuiltInNumFormats(bytes));
  }
  String two(int n) => n.toString().padLeft(2, '0');
  String ymd(int y, int m, int d) => '$y-${two(m)}-${two(d)}';
  String text(xl.Data? c) {
    final v = c?.value;
    return switch (v) {
      null => '',
      xl.TextCellValue() => v.value.toString(),
      xl.IntCellValue() => '${v.value}',
      xl.DoubleCellValue() => _trimDouble(v.value),
      xl.DateCellValue() => ymd(v.year, v.month, v.day),
      xl.DateTimeCellValue() => ymd(v.year, v.month, v.day),
      xl.BoolCellValue() => v.value ? '1' : '0',
      xl.FormulaCellValue() => v.formula,
      _ => v.toString(),
    };
  }

  final out = <String, List<List<String>>>{};
  for (final e in book.tables.entries) {
    final rows = [
      for (final r in e.value.rows) [for (final c in r) text(c).trim()],
    ].where((r) => r.any((c) => c.isNotEmpty)).toList();
    if (rows.isNotEmpty) out[e.key] = rows;
  }
  return out;
}

/// The workbook with custom number formats whose id is in the built-in range (< 164) removed from
/// xl/styles.xml. Cells keep their values; only that display format falls back to the built-in one.
List<int> fixBuiltInNumFormats(List<int> bytes) {
  final zip = ZipDecoder().decodeBytes(bytes);
  final out = Archive();
  for (final f in zip.files) {
    if (f.isFile && f.name == 'xl/styles.xml') {
      var xml = utf8.decode(f.content as List<int>, allowMalformed: true);
      xml = xml.replaceAllMapped(RegExp(r'<numFmt\b[^>]*?numFmtId="(\d+)"[^>]*?(/>|>.*?</numFmt>)', dotAll: true),
          (m) => int.parse(m[1]!) < 164 ? '' : m[0]!);
      final left = RegExp(r'<numFmt\b').allMatches(xml).length;
      xml = xml.replaceAllMapped(RegExp(r'(<numFmts\b[^>]*?count=")\d+(")'), (m) => '${m[1]}$left${m[2]}');
      if (left == 0) xml = xml.replaceAll(RegExp(r'<numFmts\b[^>]*?(/>|>\s*</numFmts>)'), '');
      final data = utf8.encode(xml);
      out.addFile(ArchiveFile(f.name, data.length, data));
    } else if (f.isFile) {
      out.addFile(ArchiveFile(f.name, f.size, f.content));
    }
  }
  return ZipEncoder().encode(out)!;
}

String _trimDouble(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

/// Arabic-aware key for comparing headers and names: no diacritics, unified alef / ya / ta marbuta,
/// no spaces or punctuation, lower case.
String normKey(String s) {
  var t = s.toLowerCase().trim();
  t = t.replaceAll(RegExp('[\u064B-\u0652\u0640]'), ''); // tashkeel + tatweel
  t = t.replaceAll(RegExp('[أإآٱ]'), 'ا').replaceAll('ة', 'ه').replaceAll('ى', 'ي').replaceAll('ؤ', 'و').replaceAll('ئ', 'ي');
  t = _westernDigits(t);
  return t.replaceAll(
    RegExp(
      r'[\s\-_/\\.,:;()\[\]{}"'
      "'"
      r'*#%]+',
    ),
    '',
  );
}

String _westernDigits(String s) {
  const ar = '٠١٢٣٤٥٦٧٨٩', fa = '۰۱۲۳۴۵۶۷۸۹';
  var t = s;
  for (var i = 0; i < 10; i++) {
    t = t.replaceAll(ar[i], '$i').replaceAll(fa[i], '$i');
  }
  return t;
}

/// Numbers as people type them in sheets: 12,500.50 / 12.500,50 / ١٢٬٥٠٠ / (300) / 1500 ج.م
double? parseAmount(String raw) {
  var s = _westernDigits(raw.trim());
  if (s.isEmpty || s == '-') return null;
  var neg = false;
  if (s.startsWith('(') && s.endsWith(')')) {
    neg = true;
    s = s.substring(1, s.length - 1);
  }
  s = s.replaceAll('٬', ',').replaceAll('٫', '.').replaceAll(RegExp(r'[^\d,.\-]'), '');
  if (s.startsWith('-')) {
    neg = !neg;
    s = s.substring(1);
  }
  if (s.isEmpty) return null;
  final hasDot = s.contains('.'), hasComma = s.contains(',');
  if (hasDot && hasComma) {
    // the last separator is the decimal one
    s = s.lastIndexOf('.') > s.lastIndexOf(',') ? s.replaceAll(',', '') : s.replaceAll('.', '').replaceAll(',', '.');
  } else if (hasComma) {
    s = RegExp(r'^\d{1,3}(,\d{3})+$').hasMatch(s) ? s.replaceAll(',', '') : s.replaceAll(',', '.');
  } else if (RegExp(r'^\d{1,3}(\.\d{3}){2,}$').hasMatch(s)) {
    s = s.replaceAll('.', ''); // 1.250.000
  }
  final v = double.tryParse(s);
  if (v == null) return null;
  return neg ? -v : v;
}

/// Dates as they appear in Egyptian sheets: 2026-09-01, 1/9/2026 (day first), 01.09.26, Excel serial 46266.
DateTime? parseDate(String raw) {
  final s = _westernDigits(raw.trim());
  if (s.isEmpty) return null;
  final iso = RegExp(r'^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})').firstMatch(s);
  if (iso != null) return _date(int.parse(iso[1]!), int.parse(iso[2]!), int.parse(iso[3]!));
  final dmy = RegExp(r'^(\d{1,2})[-/.](\d{1,2})[-/.](\d{2,4})').firstMatch(s);
  if (dmy != null) {
    var a = int.parse(dmy[1]!), b = int.parse(dmy[2]!);
    var y = int.parse(dmy[3]!);
    if (y < 100) y += 2000;
    if (b > 12 && a <= 12) (a, b) = (b, a); // month/day written US style
    return _date(y, b, a);
  }
  final serial = double.tryParse(s);
  if (serial != null && serial > 20000 && serial < 80000) {
    return DateTime(1899, 12, 30).add(Duration(days: serial.floor()));
  }
  return null;
}

DateTime? _date(int y, int m, int d) {
  if (m < 1 || m > 12 || d < 1 || d > 31 || y < 1990 || y > 2100) return null;
  final r = DateTime(y, m, d);
  return r.month == m ? r : null;
}

/// Lines that are totals or section titles, not records.
bool looksLikeTotal(List<String> row) {
  final first = row.firstWhere((c) => c.trim().isNotEmpty, orElse: () => '');
  final k = normKey(first);
  return k.startsWith('اجمالي') ||
      k.startsWith('الاجمالي') ||
      k.startsWith('مجموع') ||
      k.startsWith('المجموع') ||
      k == 'total' ||
      k.startsWith('رصيدمرحل');
}
