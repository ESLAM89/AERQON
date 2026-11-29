import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

final _money = NumberFormat('#,##0.##', 'en_US');
String money(num v) => _money.format(v);
double numOf(Object? v) => (v as num?)?.toDouble() ?? 0;
DateTime? dateOf(Object? v) => v is Timestamp ? v.toDate() : (v is DateTime ? v : null);
String dateStr(Object? v) {
  final d = dateOf(v);
  return d == null ? '' : DateFormat('yyyy/MM/dd', 'en_US').format(d);
}

String dayKey(DateTime d) => DateFormat('yyyy-MM-dd', 'en_US').format(d);
String monthKey(DateTime d) => DateFormat('yyyy-MM', 'en_US').format(d);
String timeStr(Object? v) {
  final d = dateOf(v);
  return d == null ? '--:--' : DateFormat('HH:mm', 'en_US').format(d);
}

bool sameMonth(DateTime? d, DateTime m) => d != null && d.year == m.year && d.month == m.month;

/// Accepts Arabic-Indic digits and Arabic decimal separators.
double? parseNum(String s) {
  const ar = '٠١٢٣٤٥٦٧٨٩';
  var t = s.trim();
  for (var i = 0; i < 10; i++) {
    t = t.replaceAll(ar[i], '$i');
  }
  return double.tryParse(t.replaceAll('٫', '.').replaceAll(',', '.'));
}

String arabicDate(DateTime d) {
  const days = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
  const months = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];
  return '${days[d.weekday - 1]} ${d.day} ${months[d.month - 1]} ${d.year}';
}
