// Pure Dart (no Flutter): bank statement parsing and automatic reconciliation. Tested in test_dart/.

/// One line of the bank's statement. [amount] > 0 = deposit (credit), < 0 = withdrawal (debit).
class StatementLine {
  const StatementLine({required this.id, required this.date, required this.amount, this.description = '', this.reference = ''});
  final String id, description, reference;
  final DateTime date;
  final double amount;
}

/// One movement in our books for the same bank account. [amount] > 0 = money in.
class BookEntry {
  const BookEntry({required this.id, required this.date, required this.amount, this.reference = '', this.statement = ''});
  final String id, reference, statement;
  final DateTime date;
  final double amount;
}

class ReconMatch {
  const ReconMatch(this.line, this.entry, this.score);
  final StatementLine line;
  final BookEntry entry;
  final int score;
}

class ReconResult {
  const ReconResult(this.matches, this.unmatchedLines, this.unmatchedEntries);
  final List<ReconMatch> matches;
  final List<StatementLine> unmatchedLines;
  final List<BookEntry> unmatchedEntries;

  double get statementTotal => unmatchedLines.fold<double>(0, (a, l) => a + l.amount);
  double get bookTotal => unmatchedEntries.fold<double>(0, (a, e) => a + e.amount);
}

String _norm(String s) => s.replaceAll(RegExp(r'[\s\-/#]'), '').toLowerCase();

/// One-to-one matching: same signed amount (to the piaster) within [dayTolerance] days; closer dates
/// and an equal reference (cheque / transfer number) score higher. Greedy on the best score.
ReconResult autoReconcile(List<StatementLine> lines, List<BookEntry> entries, {int dayTolerance = 5}) {
  final cands = <ReconMatch>[];
  for (final l in lines) {
    for (final e in entries) {
      if ((l.amount - e.amount).abs() >= 0.005) continue;
      final days = l.date.difference(e.date).inDays.abs();
      if (days > dayTolerance) continue;
      var score = 100 - days * 10;
      final lr = _norm(l.reference), er = _norm(e.reference);
      if (lr.isNotEmpty && er.isNotEmpty && (lr == er || lr.contains(er) || er.contains(lr))) score += 60;
      if (er.isNotEmpty && _norm(l.description).contains(er)) score += 30;
      cands.add(ReconMatch(l, e, score));
    }
  }
  cands.sort((a, b) => b.score.compareTo(a.score));
  final usedL = <String>{}, usedE = <String>{};
  final out = <ReconMatch>[];
  for (final c in cands) {
    if (usedL.contains(c.line.id) || usedE.contains(c.entry.id)) continue;
    usedL.add(c.line.id);
    usedE.add(c.entry.id);
    out.add(c);
  }
  return ReconResult(
    out,
    [for (final l in lines) if (!usedL.contains(l.id)) l],
    [for (final e in entries) if (!usedE.contains(e.id)) e],
  );
}

// ------------------------------------------------------------------ statement import

/// Parses numbers like "1,250.50", "(300)", "-300", "٣٠٠٫٥", "300 CR" / "300 DR".
double? parseAmount(String raw) {
  var s = raw.trim();
  if (s.isEmpty) return null;
  const ar = '٠١٢٣٤٥٦٧٨٩';
  for (var i = 0; i < 10; i++) {
    s = s.replaceAll(ar[i], '$i');
  }
  var neg = false;
  if (s.startsWith('(') && s.endsWith(')')) {
    neg = true;
    s = s.substring(1, s.length - 1);
  }
  final up = s.toUpperCase();
  if (up.endsWith('DR')) {
    neg = true;
    s = s.substring(0, s.length - 2);
  } else if (up.endsWith('CR')) {
    s = s.substring(0, s.length - 2);
  }
  s = s.replaceAll('٫', '.').replaceAll('٬', '').replaceAll(',', '').replaceAll(RegExp(r'[^0-9.\-]'), '');
  final v = double.tryParse(s);
  if (v == null) return null;
  return neg ? -v.abs() : v;
}

/// Accepts yyyy-MM-dd, yyyy/MM/dd, dd/MM/yyyy, dd-MM-yyyy, dd.MM.yyyy (optional time) and Excel serial days.
DateTime? parseDate(String raw) {
  final s = raw.trim().split(RegExp(r'[ T]')).first;
  if (s.isEmpty) return null;
  final serial = double.tryParse(s);
  if (serial != null && serial > 20000 && serial < 80000) {
    return DateTime(1899, 12, 30).add(Duration(days: serial.floor()));
  }
  final p = s.split(RegExp(r'[-/.]'));
  if (p.length != 3) return null;
  final a = int.tryParse(p[0]), b = int.tryParse(p[1]), c = int.tryParse(p[2]);
  if (a == null || b == null || c == null) return null;
  DateTime? mk(int y, int m, int d) => (m >= 1 && m <= 12 && d >= 1 && d <= 31) ? DateTime(y, m, d) : null;
  if (p[0].length == 4) return mk(a, b, c);
  final y = c < 100 ? 2000 + c : c;
  return mk(y, b, a); // day first (Egyptian banks)
}

const _hDate = ['date', 'value date', 'posting date', 'تاريخ', 'التاريخ', 'تاريخ الحركة', 'تاريخ القيد', 'تاريخ الاستحقاق'];
const _hDesc = ['description', 'details', 'narrative', 'particulars', 'البيان', 'الوصف', 'التفاصيل', 'بيان'];
const _hDebit = ['debit', 'withdrawal', 'withdrawals', 'مدين', 'سحب', 'مسحوبات', 'خصم'];
const _hCredit = ['credit', 'deposit', 'deposits', 'دائن', 'إيداع', 'ايداع', 'مودعات', 'اضافة', 'إضافة'];
const _hAmount = ['amount', 'المبلغ', 'القيمة', 'مبلغ'];
const _hRef = ['reference', 'ref', 'ref.', 'cheque', 'cheque no', 'المرجع', 'رقم المرجع', 'رقم الشيك', 'مرجع'];

int _col(List<String> header, List<String> keys) {
  for (var i = 0; i < header.length; i++) {
    final h = header[i].trim().toLowerCase();
    if (keys.any((k) => h == k)) return i;
  }
  for (var i = 0; i < header.length; i++) {
    final h = header[i].trim().toLowerCase();
    if (keys.any((k) => h.contains(k))) return i;
  }
  return -1;
}

class ParsedStatement {
  const ParsedStatement(this.lines, this.skipped, this.error);
  final List<StatementLine> lines;
  final int skipped; // rows that had no valid date or amount
  final String? error;
}

/// Finds the header row in the first 15 rows, maps the columns by Arabic / English names and returns
/// signed lines (debit = negative). Works with a single signed "amount" column or debit/credit columns.
ParsedStatement parseStatement(List<List<String>> rows) {
  for (var h = 0; h < rows.length && h < 15; h++) {
    final header = rows[h];
    final di = _col(header, _hDate);
    final de = _col(header, _hDebit), cr = _col(header, _hCredit), am = _col(header, _hAmount);
    if (di < 0 || (am < 0 && (de < 0 || cr < 0))) continue;
    final ds = _col(header, _hDesc), rf = _col(header, _hRef);
    final out = <StatementLine>[];
    var skipped = 0;
    String at(List<String> r, int i) => i >= 0 && i < r.length ? r[i] : '';
    for (var i = h + 1; i < rows.length; i++) {
      final r = rows[i];
      final date = parseDate(at(r, di));
      double? amount;
      if (de >= 0 && cr >= 0) {
        final d = parseAmount(at(r, de)) ?? 0, c = parseAmount(at(r, cr)) ?? 0;
        amount = (d == 0 && c == 0) ? null : c.abs() - d.abs();
      } else {
        amount = parseAmount(at(r, am));
      }
      if (date == null || amount == null || amount == 0) {
        skipped++;
        continue;
      }
      out.add(StatementLine(id: 'L${out.length + 1}', date: date, amount: amount, description: at(r, ds).trim(), reference: at(r, rf).trim()));
    }
    return ParsedStatement(out, skipped, out.isEmpty ? 'لم يتم العثور على حركات صالحة في الملف' : null);
  }
  return const ParsedStatement([], 0, 'لم يتم التعرف على أعمدة الكشف. يجب أن يحتوي على: التاريخ، والمبلغ أو (مدين / دائن)');
}
