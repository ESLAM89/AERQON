// Pure Dart (no Flutter): builds CSV / Excel / PDF bytes from a table. Tested in test_dart/.
import 'dart:convert';
import 'dart:typed_data';

import 'package:excel/excel.dart' as xl;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

enum ExportFormat {
  excel('Excel', 'xlsx', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'),
  pdf('PDF', 'pdf', 'application/pdf'),
  csv('CSV', 'csv', 'text/csv');

  const ExportFormat(this.label, this.ext, this.mime);
  final String label, ext, mime;
}

class ExportColumn {
  const ExportColumn(this.title, {this.numeric = false});
  final String title;
  final bool numeric;
}

/// A titled table ready to export. Cells may be String, num, DateTime or null.
class ExportTable {
  const ExportTable({
    required this.title,
    required this.columns,
    required this.rows,
    this.subtitle,
    this.totals,
    this.company = '',
  });
  final String title, company;
  final String? subtitle;
  final List<ExportColumn> columns;
  final List<List<Object?>> rows;
  final List<Object?>? totals; // same length as columns; null cells stay empty

  /// File name without extension, safe for every OS (Arabic letters are kept).
  String get fileStem {
    final clean = title.replaceAll(RegExp(r'[\\/:*?"<>|\s]+'), '_');
    final n = DateTime.now();
    return '${clean}_${_ymd(n, '')}_${_two(n.hour)}${_two(n.minute)}';
  }
}

final _num = NumberFormat('#,##0.##', 'en_US');
String _two(int v) => v.toString().padLeft(2, '0');
String _ymd(DateTime d, [String sep = '/']) => '${d.year}$sep${_two(d.month)}$sep${_two(d.day)}';
String _stampNow() {
  final n = DateTime.now();
  return '${_ymd(n)} ${_two(n.hour)}:${_two(n.minute)}';
}

String cellText(Object? v) {
  if (v == null) return '';
  if (v is num) return _num.format(v);
  if (v is DateTime) return _ymd(v);
  return '$v';
}

/// RFC 4180 CSV with a UTF-8 BOM so Excel opens Arabic text correctly.
Uint8List toCsv(ExportTable t) {
  String q(Object? v) {
    final s = v is num ? '$v' : safeCellText(cellText(v));
    return RegExp(r'[",\n\r]').hasMatch(s) ? '"${s.replaceAll('"', '""')}"' : s;
  }

  final b = StringBuffer('﻿');
  b.writeln(t.columns.map((c) => q(c.title)).join(','));
  for (final r in t.rows) {
    b.writeln(r.map(q).join(','));
  }
  if (t.totals != null) b.writeln(t.totals!.map(q).join(','));
  return Uint8List.fromList(utf8.encode(b.toString()));
}

/// Parses CSV text (quotes, escaped quotes, CRLF, BOM) into rows of strings.
List<List<String>> parseCsv(String text) {
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var inQ = false;
  final s = text.startsWith('﻿') ? text.substring(1) : text;
  for (var i = 0; i < s.length; i++) {
    final ch = s[i];
    if (inQ) {
      if (ch == '"') {
        if (i + 1 < s.length && s[i + 1] == '"') {
          cell.write('"');
          i++;
        } else {
          inQ = false;
        }
      } else {
        cell.write(ch);
      }
    } else if (ch == '"') {
      inQ = true;
    } else if (ch == ',' || ch == ';' || ch == '\t') {
      row.add(cell.toString());
      cell.clear();
    } else if (ch == '\n' || ch == '\r') {
      if (ch == '\r' && i + 1 < s.length && s[i + 1] == '\n') i++;
      row.add(cell.toString());
      cell.clear();
      if (row.any((c) => c.trim().isNotEmpty)) rows.add(row);
      row = <String>[];
    } else {
      cell.write(ch);
    }
  }
  row.add(cell.toString());
  if (row.any((c) => c.trim().isNotEmpty)) rows.add(row);
  return rows;
}

xl.CellValue? _xlCell(Object? v) {
  if (v == null) return null;
  if (v is int) return xl.IntCellValue(v);
  if (v is num) return xl.DoubleCellValue(v.toDouble());
  if (v is DateTime) return xl.DateCellValue(year: v.year, month: v.month, day: v.day);
  return xl.TextCellValue('$v'); // .xlsx text cells are never run as formulas
}

/// In a CSV file, text that starts like a formula (=, +, -, @) is opened by Excel as a formula. A record
/// typed as "=HYPERLINK(...)" must stay text, so it gets a leading apostrophe.
String safeCellText(String s) => s.isNotEmpty && '=+-@\t\r'.contains(s[0]) && double.tryParse(s) == null ? "'$s" : s;

/// One right-to-left sheet with a bold header, the rows and an optional totals row.
Uint8List toExcel(ExportTable t) {
  final book = xl.Excel.createExcel();
  final name = t.title.length > 28 ? t.title.substring(0, 28) : t.title;
  final defaultSheet = book.getDefaultSheet() ?? 'Sheet1';
  book.rename(defaultSheet, name);
  final sh = book[name];
  sh.isRTL = true;
  final head = xl.CellStyle(bold: true, fontColorHex: xl.ExcelColor.white, backgroundColorHex: xl.ExcelColor.fromHexString('#1E3A5F'));
  final bold = xl.CellStyle(bold: true, backgroundColorHex: xl.ExcelColor.fromHexString('#F1F5F9'));
  var r = 0;
  void styledRow(List<Object?> cells, xl.CellStyle? style) {
    sh.appendRow([for (final c in cells) _xlCell(c)]);
    if (style != null) {
      for (var c = 0; c < cells.length; c++) {
        sh.cell(xl.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r)).cellStyle = style;
      }
    }
    r++;
  }

  styledRow([t.company.isEmpty ? t.title : '${t.company} - ${t.title}'], xl.CellStyle(bold: true, fontSize: 14));
  if (t.subtitle != null) styledRow([t.subtitle], null);
  styledRow([for (final c in t.columns) c.title], head);
  for (final row in t.rows) {
    styledRow(row, null);
  }
  if (t.totals != null) styledRow(t.totals!, bold);
  for (var c = 0; c < t.columns.length; c++) {
    sh.setColumnWidth(c, t.columns[c].numeric ? 16 : 26);
  }
  return Uint8List.fromList(book.encode() ?? const []);
}

/// Arabic, right-to-left PDF report. [regular] / [bold] are TTF bytes of an Arabic font (Cairo).
Future<Uint8List> toPdf(ExportTable t, {required ByteData regular, required ByteData bold}) async {
  final theme = pw.ThemeData.withFont(base: pw.Font.ttf(regular), bold: pw.Font.ttf(bold));
  final doc = pw.Document(theme: theme, title: t.title, author: 'AERQON');
  const navy = PdfColor.fromInt(0xFF1E3A5F);
  final landscape = t.columns.length > 6;
  final data = [
    for (final r in t.rows) [for (final c in r) cellText(c)],
    if (t.totals != null) [for (final c in t.totals!) cellText(c)],
  ];
  final lastIsTotal = t.totals != null;
  doc.addPage(pw.MultiPage(
    pageFormat: landscape ? PdfPageFormat.a4.landscape : PdfPageFormat.a4,
    textDirection: pw.TextDirection.rtl,
    margin: const pw.EdgeInsets.all(28),
    header: (ctx) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Row(children: [
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            if (t.company.isNotEmpty) pw.Text(t.company, style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey700)),
            pw.Text(t.title, style: pw.TextStyle(fontSize: 17, fontWeight: pw.FontWeight.bold, color: navy)),
            if (t.subtitle != null) pw.Text(t.subtitle!, style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
          ]),
        ),
        pw.Text('AERQON', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: navy, letterSpacing: 2)),
      ]),
      pw.SizedBox(height: 6),
      pw.Divider(color: navy, thickness: 1.2),
      pw.SizedBox(height: 4),
    ]),
    footer: (ctx) => pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
      pw.Text('تاريخ الإصدار ${_stampNow()}',
          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
      pw.Text('صفحة ${ctx.pageNumber} من ${ctx.pagesCount}', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
    ]),
    build: (ctx) => [
      pw.TableHelper.fromTextArray(
        headers: [for (final c in t.columns) c.title],
        data: data,
        headerStyle: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold, fontSize: 9.5),
        headerDecoration: const pw.BoxDecoration(color: navy),
        cellStyle: const pw.TextStyle(fontSize: 9),
        cellAlignments: {for (var i = 0; i < t.columns.length; i++) i: t.columns[i].numeric ? pw.Alignment.centerLeft : pw.Alignment.centerRight},
        headerAlignment: pw.Alignment.centerRight,
        oddRowDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF5F7FA)),
        border: pw.TableBorder.all(color: PdfColors.grey300, width: .5),
        cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
        rowDecoration: null,
      ),
      if (lastIsTotal) pw.SizedBox(height: 4),
      pw.Text('عدد السجلات: ${t.rows.length}', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
    ],
  ));
  return doc.save();
}

/// First sheet of an .xlsx file as rows of text (dates as yyyy-MM-dd), for statement import.
List<List<String>> excelRows(List<int> bytes, {bool withTime = false}) {
  final book = xl.Excel.decodeBytes(bytes);
  if (book.tables.isEmpty) return const [];
  final sheet = book.tables.values.first;
  String text(xl.Data? d) {
    final v = d?.value;
    return switch (v) {
      null => '',
      xl.TextCellValue() => v.value.toString(),
      xl.IntCellValue() => '${v.value}',
      xl.DoubleCellValue() => '${v.value}',
      xl.DateCellValue() => _ymd(DateTime(v.year, v.month, v.day), '-'),
      xl.DateTimeCellValue() => withTime
          ? '${_ymd(DateTime(v.year, v.month, v.day), '-')} ${_hms(v.hour, v.minute, v.second)}'
          : _ymd(DateTime(v.year, v.month, v.day), '-'),
      xl.TimeCellValue() => _hms(v.hour, v.minute, v.second),
      _ => v.toString(),
    };
  }

  return [for (final r in sheet.rows) [for (final c in r) text(c)]];
}

String _hms(int h, int m, int s) => '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
