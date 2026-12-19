// Concrete exchanged with other plants (pure Dart, unit-tested in test_dart/erp_tests.dart).
//  - 'out': another plant TOOK concrete from us  -> they owe us cubic metres
//  - 'in' : we TOOK concrete from another plant   -> we owe them cubic metres
// Balance of a partner = opening + out - in   (positive = they owe us, negative = we owe them).

typedef XRec = Map<String, dynamic>;

double _n(Object? v) => v is num ? v.toDouble() : (v is String ? double.tryParse(v) ?? 0 : 0);

DateTime? _date(Object? v) {
  if (v is DateTime) return v;
  try {
    return (v as dynamic)?.toDate() as DateTime?; // Firestore Timestamp
  } catch (_) {
    return null;
  }
}

class XMove {
  XMove(this.id, this.data);
  final String id;
  final XRec data;
  bool get isOut => data['direction'] != 'in';
  bool get voided => data['voided'] == true;
  double get qty => _n(data['qty']);
  double get unitPrice => _n(data['unitPrice']);
  double get value => qty * unitPrice;
  String get partnerId => '${data['partnerId'] ?? ''}';
  DateTime get date => _date(data['date']) ?? _date(data['createdAt']) ?? DateTime(2000);
}

class XRow {
  XRow(this.move, this.balance);
  final XMove move;
  final double balance; // after this movement
}

class XStatement {
  XStatement(this.opening, this.rows, this.out, this.inn, this.outValue, this.inValue);
  final double opening; // balance before the period
  final List<XRow> rows; // oldest first
  final double out, inn; // m3 in the period
  final double outValue, inValue;
  double get closing => opening + out - inn;
}

/// Statement of one partner plant for [from, to) (null = open-ended).
XStatement exchangeStatement(List<XMove> moves, String partnerId, {double opening = 0, DateTime? from, DateTime? to}) {
  final mine = moves.where((m) => m.partnerId == partnerId && !m.voided).toList()..sort((a, b) => a.date.compareTo(b.date));
  var bal = opening;
  double out = 0, inn = 0, outV = 0, inV = 0;
  final rows = <XRow>[];
  var open = opening;
  for (final m in mine) {
    final delta = m.isOut ? m.qty : -m.qty;
    if (from != null && m.date.isBefore(from)) {
      open += delta;
      bal += delta;
      continue;
    }
    if (to != null && !m.date.isBefore(to)) break;
    bal += delta;
    if (m.isOut) {
      out += m.qty;
      outV += m.value;
    } else {
      inn += m.qty;
      inV += m.value;
    }
    rows.add(XRow(m, bal));
  }
  return XStatement(open, rows, out, inn, outV, inV);
}

/// Balance of every partner (partnerId -> m3), opening balances included.
Map<String, double> exchangeBalances(List<XMove> moves, Map<String, double> openings) {
  final out = {...openings};
  for (final m in moves) {
    if (m.voided) continue;
    out[m.partnerId] = (out[m.partnerId] ?? 0) + (m.isOut ? m.qty : -m.qty);
  }
  return out;
}

String balanceWords(double b) {
  if (b.abs() < 0.005) return 'متساوية';
  return b > 0 ? 'لنا عندهم' : 'لهم عندنا';
}
