// Pure Dart: attendance logs exported from fingerprint devices (ZKTeco and others, CSV / Excel)
// -> first punch = check-in, last punch = check-out, per person per day. Tested in test/widget_test.dart.

class Punch {
  const Punch(this.deviceId, this.name, this.at);
  final String deviceId, name;
  final DateTime at;
}

class DayAttendance {
  const DayAttendance(this.deviceId, this.name, this.day, this.checkIn, this.checkOut, this.punches);
  final String deviceId, name, day; // day = yyyy-MM-dd
  final DateTime checkIn;
  final DateTime? checkOut; // null when there is a single punch
  final int punches;
}

String _two(int v) => v.toString().padLeft(2, '0');
String dayOf(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

/// Parses "2026-11-29 07:58:12", "29/11/2026 07:58", "2026/11/29 7:58 AM", or date + time in two columns.
DateTime? parsePunchTime(String date, [String time = '']) {
  var s = '${date.trim()} ${time.trim()}'.trim().replaceAll('T', ' ');
  final pm = RegExp(r'\b(PM|م)\b', caseSensitive: false).hasMatch(s);
  final am = RegExp(r'\b(AM|ص)\b', caseSensitive: false).hasMatch(s);
  s = s.replaceAll(RegExp(r'\b(AM|PM|ص|م)\b', caseSensitive: false), '').trim();
  final parts = s.split(RegExp(r'\s+'));
  if (parts.isEmpty) return null;
  final d = parts[0].split(RegExp(r'[-/.]'));
  if (d.length != 3) return null;
  final a = int.tryParse(d[0]), b = int.tryParse(d[1]), c = int.tryParse(d[2]);
  if (a == null || b == null || c == null) return null;
  final (y, m, day) = d[0].length == 4 ? (a, b, c) : (c < 100 ? 2000 + c : c, b, a);
  var h = 0, mi = 0, sec = 0;
  if (parts.length > 1) {
    final t = parts[1].split(':');
    h = int.tryParse(t[0]) ?? 0;
    mi = t.length > 1 ? int.tryParse(t[1]) ?? 0 : 0;
    sec = t.length > 2 ? int.tryParse(t[2]) ?? 0 : 0;
    if (pm && h < 12) h += 12;
    if (am && h == 12) h = 0;
  }
  if (m < 1 || m > 12 || day < 1 || day > 31 || h > 23 || mi > 59) return null;
  return DateTime(y, m, day, h, mi, sec);
}

const _hId = ['ac-no', 'ac no', 'userid', 'user id', 'enroll', 'no.', 'id', 'رقم البصمة', 'رقم الموظف', 'الكود', 'رقم'];
const _hName = ['name', 'الاسم', 'اسم الموظف'];
const _hDateTime = ['datetime', 'date time', 'time', 'checktime', 'check time', 'التاريخ والوقت', 'الوقت'];
const _hDate = ['date', 'التاريخ'];
const _hClock = ['clock', 'hour', 'الساعة'];

int _find(List<String> header, List<String> keys, {Set<int> skip = const {}}) {
  for (final exact in [true, false]) {
    for (var i = 0; i < header.length; i++) {
      if (skip.contains(i)) continue;
      final h = header[i].trim().toLowerCase();
      if (keys.any((k) => exact ? h == k : h.contains(k))) return i;
    }
  }
  return -1;
}

/// Reads the device export. Returns punches and the number of unreadable rows.
(List<Punch>, int) parsePunches(List<List<String>> rows) {
  for (var h = 0; h < rows.length && h < 10; h++) {
    final header = rows[h];
    final id = _find(header, _hId);
    if (id < 0) continue;
    final name = _find(header, _hName, skip: {id});
    var dt = _find(header, _hDateTime, skip: {id, name});
    final date = _find(header, _hDate, skip: {id, name, dt});
    final clock = _find(header, _hClock, skip: {id, name, dt, date});
    if (dt < 0 && date < 0) continue;
    final out = <Punch>[];
    var bad = 0;
    for (final r in rows.skip(h + 1)) {
      String at(int i) => i >= 0 && i < r.length ? r[i] : '';
      final when = dt >= 0 && date < 0 ? parsePunchTime(at(dt)) : parsePunchTime(at(date >= 0 ? date : dt), at(clock >= 0 ? clock : dt));
      if (at(id).trim().isEmpty || when == null) {
        if (r.any((c) => c.trim().isNotEmpty)) bad++;
        continue;
      }
      out.add(Punch(at(id).trim(), at(name).trim(), when));
    }
    return (out, bad);
  }
  return (const [], rows.length);
}

/// Groups punches per person and day: first = check-in, last = check-out.
List<DayAttendance> groupPunches(List<Punch> punches) {
  final map = <String, List<Punch>>{};
  for (final p in punches) {
    map.putIfAbsent('${p.deviceId}|${dayOf(p.at)}', () => []).add(p);
  }
  return [
    for (final l in map.values)
      () {
        l.sort((a, b) => a.at.compareTo(b.at));
        return DayAttendance(l.first.deviceId, l.first.name, dayOf(l.first.at), l.first.at, l.length > 1 ? l.last.at : null, l.length);
      }(),
  ]..sort((a, b) => '${a.day}${a.deviceId}'.compareTo('${b.day}${b.deviceId}'));
}

/// ZKTeco "attlog.dat" style logs without a header: "  12\t2026-11-29 07:58:12\t1\t0\t1\t0".
List<Punch> parseDatLog(String text) {
  final out = <Punch>[];
  for (final line in text.split(RegExp(r'\r?\n'))) {
    final t = line.trim().split(RegExp(r'\s+'));
    if (t.length < 3) continue;
    final when = parsePunchTime(t[1], t[2]);
    if (when != null && t[0].isNotEmpty) out.add(Punch(t[0], '', when));
  }
  return out;
}
