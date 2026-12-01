// Pure Dart (no Flutter): company letterhead, electronic stamp, price quotation PDF and cube test report PDF.
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../features/lab/domain/cube.dart';

const _blue = PdfColor.fromInt(0xFF2F5597);
const _navy = PdfColor.fromInt(0xFF1E3A5F);
const _stampBlue = PdfColor.fromInt(0xFF1F4FD1);

final _arabic = RegExp(r'[؀-ۿ]');
pw.TextDirection dirOf(String s) => _arabic.hasMatch(s) ? pw.TextDirection.rtl : pw.TextDirection.ltr;

/// Company identity printed on documents. Images are PNG / JPG bytes (optional).
class Branding {
  const Branding({
    this.name = '',
    this.nameEn = '',
    this.tagline = 'FOR READY-MIX CONCRETE',
    this.address = '',
    this.phones = '',
    this.email = '',
    this.logo,
    this.companyStamp,
    this.labStamp,
    this.companyStampText = '',
    this.labStampText = '',
  });
  final String name, nameEn, tagline, address, phones, email, companyStampText, labStampText;
  final Uint8List? logo, companyStamp, labStamp;
}

pw.ThemeData pdfTheme(ByteData regular, ByteData bold) => pw.ThemeData.withFont(base: pw.Font.ttf(regular), bold: pw.Font.ttf(bold));

pw.Widget _logo(Branding b, {double height = 60}) {
  if (b.logo != null) return pw.Image(pw.MemoryImage(b.logo!), height: height, fit: pw.BoxFit.contain);
  final title = b.nameEn.isNotEmpty ? b.nameEn : b.name;
  return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, mainAxisSize: pw.MainAxisSize.min, children: [
    pw.Text(title, textDirection: dirOf(title), style: const pw.TextStyle(fontSize: 26, color: _navy)),
    if (b.tagline.isNotEmpty) pw.Text(b.tagline, style: pw.TextStyle(fontSize: 8, color: _navy, fontWeight: pw.FontWeight.bold, letterSpacing: .5)),
  ]);
}

pw.Widget _contactLines(Branding b, {pw.CrossAxisAlignment align = pw.CrossAxisAlignment.end}) =>
    pw.Column(crossAxisAlignment: align, children: [
      for (final l in b.address.split('\n').where((e) => e.trim().isNotEmpty))
        pw.Text(l.trim(), textDirection: dirOf(l), style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey800)),
      if (b.phones.isNotEmpty) pw.Padding(padding: const pw.EdgeInsets.only(top: 6), child: pw.Text(b.phones, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey800))),
      if (b.email.isNotEmpty) pw.Padding(padding: const pw.EdgeInsets.only(top: 4), child: pw.Text(b.email, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey800))),
    ]);

/// Uploaded stamp image, or a drawn rectangular rubber stamp with the given text.
pw.Widget stampWidget(Uint8List? image, String line1, String line2, {double width = 130}) {
  if (image != null) return pw.Image(pw.MemoryImage(image), width: width, fit: pw.BoxFit.contain);
  if (line1.trim().isEmpty) return pw.SizedBox();
  return pw.Transform.rotate(
    angle: .035,
    child: pw.Container(
      constraints: pw.BoxConstraints(minWidth: width * .7, maxWidth: width * 1.6),
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: pw.BoxDecoration(border: pw.Border.all(color: _stampBlue, width: 2.2), borderRadius: pw.BorderRadius.circular(3)),
      child: pw.Column(mainAxisSize: pw.MainAxisSize.min, children: [
        pw.Text(line1, textDirection: dirOf(line1), textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: 17, fontWeight: pw.FontWeight.bold, color: _stampBlue)),
        if (line2.trim().isNotEmpty)
          pw.Text(line2, textDirection: dirOf(line2), textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: _stampBlue)),
      ]),
    ),
  );
}

// ------------------------------------------------------------------ price quotation

class QuotationRow {
  const QuotationRow(this.strength, this.cement, this.price);
  final double strength, cement, price;
  Map<String, dynamic> toJson() => {'strength': strength, 'cement': cement, 'price': price};
  factory QuotationRow.fromJson(Map m) =>
      QuotationRow((m['strength'] as num?)?.toDouble() ?? 0, (m['cement'] as num?)?.toDouble() ?? 0, (m['price'] as num?)?.toDouble() ?? 0);
}

/// Default wording (taken from the company's own template); editable per quotation and saved as the new default.
const kQuotationIntro = 'بالإشارة إلى الموضوع عاليه وبناءً على طلب العميل بالمحتوى الأسمنتي والإجهاد المطلوب تتشرف '
    'شركتنا بتقديم عرض سعر توريد خرسانة جاهزة بالجدول أدناه';
const kQuotationNotes = <String>[
  'تكسير المكعبات والمعالجة داخل المحطة.',
  'هذه الأسعار على أساس السعر الحالي للخامات، وفي حالة تغير أسعار الخامات سيتم تغيير سعر الخرسانة تبعاً.',
  'تسوية الطريق لدخول المضخة والسيارات بطريقة سليمة مسئولية العميل.',
  'الشركة مسئولة مسئولية كاملة عن نجاح اختبارات التكسير للمكعبات.',
  'على العميل اتخاذ الاحتياطات اللازمة في الخرسانة العادية بوضع مشمع على الأرض لتجنب حدوث شروخ الخرسانة مع مراعاة الهز الجيد '
      'لتلافي حدوث تعشيش طبقاً للمواصفات الهندسية للخرسانة العادية.',
  'معالجة الخرسانة أثناء فترة التصلد مسئولية العميل.',
  'تلتزم الشركة طرفنا بتوفير كمية الخرسانة المطلوبة.',
  'هذه الأسعار شاملة الضخ.',
  'هذه الأسعار شاملة الكارتة والميزان.',
];

class QuotationDoc {
  const QuotationDoc({
    required this.number,
    required this.date,
    required this.rows,
    this.title = 'عرض أسعار توريد خرسانة',
    this.customer = '',
    this.project = '',
    this.intro = kQuotationIntro,
    this.notes = kQuotationNotes,
    this.vatIncluded = false,
    this.signerTitle = 'مدير عام الشركة',
    this.signerName = '',
    this.validityDays = 0,
    this.stamp = true,
    this.currency = 'ج.م',
  });
  final String number, title, customer, project, intro, signerTitle, signerName, currency;
  final DateTime date;
  final List<QuotationRow> rows;
  final List<String> notes;
  final bool vatIncluded, stamp;
  final int validityDays;
}

String _n(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
String _ymd(DateTime d) => '${d.year}-${d.month}-${d.day}';

Future<Uint8List> quotationPdf(QuotationDoc q, Branding b, {required ByteData regular, required ByteData bold}) async {
  final doc = pw.Document(theme: pdfTheme(regular, bold), title: q.number);
  final boldU = pw.TextStyle(fontWeight: pw.FontWeight.bold, decoration: pw.TextDecoration.underline, fontSize: 12.5);
  pw.Widget cell(String t, {bool head = false}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 1),
        child: pw.Text(t, textAlign: pw.TextAlign.center, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, decoration: pw.TextDecoration.underline, fontSize: head ? 11.5 : 12)),
      );

  // RTL tables are laid out left-to-right by the pdf package: list the cells from the left edge.
  pw.TableRow row3(String a, String b, String c, {bool head = false}) => pw.TableRow(children: [cell(c, head: head), cell(b, head: head), cell(a, head: head)]);
  final noteStyle = pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.5, lineSpacing: -2);

  doc.addPage(pw.MultiPage(
    pageTheme: pw.PageTheme(
      pageFormat: PdfPageFormat.a4,
      textDirection: pw.TextDirection.rtl,
      margin: const pw.EdgeInsets.fromLTRB(52, 46, 52, 46),
      buildBackground: (ctx) => pw.FullPage(
        ignoreMargins: true,
        child: pw.Padding(
          padding: const pw.EdgeInsets.all(26),
          child: pw.Container(decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.black, width: 1.2))),
        ),
      ),
    ),
    build: (ctx) => [
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(child: _contactLines(b, align: pw.CrossAxisAlignment.start)),
        _logo(b, height: 64),
      ]),
      pw.SizedBox(height: 10),
      pw.Container(height: 3, margin: const pw.EdgeInsets.symmetric(horizontal: 50), color: _navy),
      pw.SizedBox(height: 14),
      pw.Center(child: pw.Text(q.title, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: _blue))),
      if (q.number.isNotEmpty) pw.Center(child: pw.Text('رقم ${q.number}', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700))),
      pw.SizedBox(height: 10),
      if (q.customer.isNotEmpty) pw.Text('السادة / ${q.customer}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12.5)),
      if (q.project.isNotEmpty) pw.Text('المشروع / ${q.project}', style: const pw.TextStyle(fontSize: 11)),
      if (q.customer.isNotEmpty || q.project.isNotEmpty) pw.SizedBox(height: 6),
      pw.Text(q.intro, style: boldU),
      pw.SizedBox(height: 4),
      pw.Text('وذلك كما يلي:-', style: boldU.copyWith(fontSize: 11)),
      pw.SizedBox(height: 8),
      pw.Table(
        border: pw.TableBorder.all(width: .8),
        children: [
          row3('إجهاد كجم/سم2', 'محتوى الأسمنت', 'السعر', head: true),
          for (final r in q.rows) row3(_n(r.strength), _n(r.cement), _n(r.price)),
        ],
      ),
      pw.SizedBox(height: 10),
      pw.Text('•  ${q.vatIncluded ? 'الأسعار الموضحة شاملة ضريبة القيمة المضافة.' : 'الأسعار الموضحة غير شاملة ضريبة القيمة المضافة.'}',
          style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11.5)),
      if (q.validityDays > 0)
        pw.Text('•  هذا العرض سارٍ لمدة ${q.validityDays} يوماً من تاريخه.', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11.5)),
      if (q.notes.isNotEmpty) ...[
        pw.SizedBox(height: 8),
        pw.Text('ملاحظات:-', style: boldU.copyWith(fontSize: 11)),
        pw.SizedBox(height: 2),
        for (var i = 0; i < q.notes.length; i++)
          pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.SizedBox(width: 18, child: pw.Text('-${i + 1}', style: noteStyle)),
            pw.Expanded(child: pw.Text(q.notes[i], textAlign: pw.TextAlign.justify, style: noteStyle)),
          ]),
      ],
      pw.SizedBox(height: 12),
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
        pw.Expanded(child: pw.Text('تحريراً في ${_ymd(q.date)}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12))),
        pw.Column(children: [
          pw.Text(q.signerTitle, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 15)),
          pw.SizedBox(height: 6),
          pw.Text(q.signerName, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 14)),
        ]),
        pw.SizedBox(width: 24),
        if (q.stamp) stampWidget(b.companyStamp, b.companyStampText.isEmpty ? b.name : b.companyStampText, '', width: 120),
        pw.SizedBox(width: 30),
      ]),
    ],
  ));
  return doc.save();
}

// ------------------------------------------------------------------ cube test report

class CubeReportDoc {
  const CubeReportDoc({
    required this.number,
    required this.testDate,
    required this.castDate,
    required this.cubes,
    this.sideCm = 15,
    this.grade = 0,
    this.mixStrength = 0,
    this.project = '',
    this.consultant = '',
    this.castBy = '',
    this.element = '',
    this.curingBy = 'THE OWNER',
    this.curingType = 'Submerged In Water',
    this.managerTitle = 'QC/ Manager',
    this.managerName = '',
    this.averageOverride,
    this.stamp = true,
    this.remarks = '',
  });
  final String number, project, consultant, castBy, element, curingBy, curingType, managerTitle, managerName, remarks;
  final DateTime testDate, castDate;
  final List<CubeSample> cubes;
  final double sideCm, grade, mixStrength;
  final double? averageOverride;
  final bool stamp;

  CubeCalc get calc => CubeCalc(sideCm: sideCm);
  int get age => cubeAge(castDate, testDate);
  double get average => averageOverride ?? calc.average(cubes);
  double get percentage => calc.percentage(average, grade);
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
String labDate(DateTime d) => '${d.day.toString().padLeft(2, '0')}-${_months[d.month - 1]}-${d.year}';

Future<Uint8List> cubeReportPdf(CubeReportDoc r, Branding b, {required ByteData regular, required ByteData bold}) async {
  final doc = pw.Document(theme: pdfTheme(regular, bold), title: r.number);
  final c = r.calc;
  pw.Widget t(String s, {double size = 10, bool strong = false, pw.TextAlign align = pw.TextAlign.center}) => pw.Text(s,
      textDirection: dirOf(s), textAlign: align, style: pw.TextStyle(fontSize: size, fontWeight: strong ? pw.FontWeight.bold : null));
  pw.Widget box(String s, {bool strong = false, PdfColor? fill, double h = 24, double size = 10}) => pw.Container(
        height: h,
        alignment: pw.Alignment.center,
        padding: const pw.EdgeInsets.symmetric(horizontal: 1),
        decoration: pw.BoxDecoration(color: fill, border: pw.Border.all(width: .6)),
        child: t(s, strong: strong, size: size),
      );

  // info grid: label | value | label | value
  final info = [
    ('Test Date', labDate(r.testDate), 'Date Of Casting / Age', '${labDate(r.castDate)} ( ${r.age} Days )'),
    ('Sample Dimensions', '${_n(r.sideCm)} x ${_n(r.sideCm)} x ${_n(r.sideCm)} cm', 'Site / Project', r.project),
    ('Concrete Grade', '${_n(r.grade)}  kg/cm2', 'Consultant', r.consultant),
  ];

  // cube table with merged columns (date, age, average, percentage)
  final n = r.cubes.length;
  const rowH = 26.0;
  final cols = <(String, int, List<String>?, String?)>[
    ('Cube Ident. NO.', 10, [for (final x in r.cubes) x.id], null),
    ('Unit Weight\n(gm/cm3)', 9, [for (final x in r.cubes) c.unitWeight(x.weightG).toStringAsFixed(2)], null),
    ('Weight Of\nSample', 9, [for (final x in r.cubes) _n(x.weightG)], null),
    ('Date 0f Testing', 10, null, labDate(r.testDate)),
    ('Age of\nCubes ( Days )', 9, null, '${r.age}'),
    ('Reading\n( KN )', 8, [for (final x in r.cubes) _n(x.readingKn)], null),
    ('Comp.Strength\n(kg/cm2)', 9, [for (final x in r.cubes) c.strength(x.readingKn).toStringAsFixed(1)], null),
    ('Average Stress\n(kg/cm2)', 9, null, r.average.toStringAsFixed(1)),
    ('Percentage', 9, null, '${r.percentage.toStringAsFixed(1)}%'),
  ];

  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.fromLTRB(34, 30, 34, 26),
    build: (ctx) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
      pw.Align(alignment: pw.Alignment.centerLeft, child: _logo(b, height: 64)),
      pw.SizedBox(height: 26),
      pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Column(children: [
          t('Quality Control Department', size: 10.5, strong: true),
          pw.SizedBox(height: 4),
          t('Compression Test Report', size: 10.5, strong: true),
          pw.SizedBox(height: 2),
          t('إدارة مراقبة الجودة', size: 9.5, strong: true),
        ]),
      ),
      pw.SizedBox(height: 14),
      pw.Center(child: t('Cube Test Report', size: 14, strong: true)),
      if (r.number.isNotEmpty) pw.Center(child: t('Report No. ${r.number}', size: 8)),
      pw.SizedBox(height: 10),
      pw.Table(
        border: pw.TableBorder.all(width: .6),
        columnWidths: const {0: pw.FlexColumnWidth(2), 1: pw.FlexColumnWidth(3), 2: pw.FlexColumnWidth(2.4), 3: pw.FlexColumnWidth(2.2)},
        children: [
          for (final i in info)
            pw.TableRow(children: [
              pw.Padding(padding: const pw.EdgeInsets.all(3), child: t(i.$1, strong: true)),
              pw.Padding(padding: const pw.EdgeInsets.all(3), child: t(i.$2)),
              pw.Padding(padding: const pw.EdgeInsets.all(3), child: t(i.$3, strong: true)),
              pw.Padding(padding: const pw.EdgeInsets.all(3), child: t(i.$4)),
            ]),
        ],
      ),
      pw.SizedBox(height: 16),
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            for (final (k, v) in [('Cast by :-', r.castBy), ('Mix Strength :-', '${_n(r.mixStrength)}    kg /cm2'), ('Element :-', r.element)])
              pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 4),
                child: pw.Row(children: [pw.SizedBox(width: 90, child: t(k, strong: true, align: pw.TextAlign.left)), t(v)]),
              ),
          ]),
        ),
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            for (final (k, v) in [('Area Loaded :-', '${_n(c.area)} cm2'), ('Curing by :-', r.curingBy), ('Type of Curing :-', r.curingType)])
              pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 4),
                child: pw.Row(children: [pw.SizedBox(width: 100, child: t(k, strong: true, align: pw.TextAlign.left)), t(v)]),
              ),
          ]),
        ),
      ]),
      pw.SizedBox(height: 14),
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        for (final col in cols)
          pw.Expanded(
            flex: col.$2,
            child: pw.Column(children: [
              box(col.$1, h: 46, size: 7.5),
              if (col.$3 != null)
                for (final v in col.$3!) box(v, strong: true, h: rowH)
              else
                box(col.$4!, strong: true, h: rowH * (n == 0 ? 1 : n), fill: col.$1.startsWith('Average') || col.$1 == 'Percentage' ? PdfColors.grey200 : null),
            ]),
          ),
      ]),
      if (r.remarks.isNotEmpty) ...[pw.SizedBox(height: 8), t('Remarks: ${r.remarks}', align: pw.TextAlign.left)],
      pw.SizedBox(height: 22),
      pw.Padding(
        padding: const pw.EdgeInsets.only(left: 30),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          t(r.managerTitle, strong: true),
          pw.SizedBox(height: 4),
          t(r.managerName, size: 13),
          pw.SizedBox(height: 10),
          if (r.stamp) stampWidget(b.labStamp, b.labStampText.isEmpty ? b.name : b.labStampText, b.labStamp == null ? 'معمل' : '', width: 150),
        ]),
      ),
      pw.Spacer(),
      pw.Container(height: 2, color: _blue, margin: const pw.EdgeInsets.symmetric(horizontal: 60)),
      pw.SizedBox(height: 4),
      pw.Center(child: pw.Text(b.address.replaceAll('\n', ', '), textDirection: dirOf(b.address), style: const pw.TextStyle(fontSize: 9.5, color: _blue))),
      pw.Center(child: pw.Text('${b.email}        ${b.phones}', style: const pw.TextStyle(fontSize: 9.5, color: _blue))),
    ]),
  ));
  return doc.save();
}
