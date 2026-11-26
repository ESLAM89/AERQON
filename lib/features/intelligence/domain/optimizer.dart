import 'dart:math' as math;

/// Pure Dart (no Flutter): operations-research models used by Mixora Intelligence.
/// Nothing here invents data: every function takes real inputs and reports what is missing.

// ---------------------------------------------------------------- Linear programming

enum LpStatus { optimal, unbounded, invalid }

class LpResult {
  const LpResult(this.status, this.x, this.objective, [this.note = '']);
  final LpStatus status;
  final List<double> x;
  final double objective;
  final String note;
}

/// Maximise c·x subject to A·x <= b, x >= 0, with every b >= 0 (simplex, Bland's rule).
LpResult simplexMax(List<double> c, List<List<double>> a, List<double> b) {
  final n = c.length, m = b.length;
  if (n == 0 || a.length != m || a.any((r) => r.length != n)) {
    return const LpResult(LpStatus.invalid, [], 0, 'أبعاد النموذج غير صحيحة');
  }
  if (b.any((v) => v < 0)) {
    return const LpResult(LpStatus.invalid, [], 0, 'قيد بحد سالب - راجع أرصدة المخزن');
  }
  const eps = 1e-9;
  final cols = n + m + 1;
  final t = List.generate(m + 1, (_) => List<double>.filled(cols, 0));
  for (var i = 0; i < m; i++) {
    for (var j = 0; j < n; j++) {
      t[i][j] = a[i][j];
    }
    t[i][n + i] = 1;
    t[i][cols - 1] = b[i];
  }
  for (var j = 0; j < n; j++) {
    t[m][j] = -c[j];
  }
  final basis = List<int>.generate(m, (i) => n + i);

  for (var iter = 0; iter < 5000; iter++) {
    var enter = -1;
    for (var j = 0; j < cols - 1; j++) {
      if (t[m][j] < -eps) {
        enter = j; // Bland: first improving column
        break;
      }
    }
    if (enter < 0) break;
    var leave = -1;
    var best = double.infinity;
    for (var i = 0; i < m; i++) {
      if (t[i][enter] > eps) {
        final ratio = t[i][cols - 1] / t[i][enter];
        if (ratio < best - eps || ((ratio - best).abs() <= eps && leave >= 0 && basis[i] < basis[leave])) {
          best = ratio;
          leave = i;
        }
      }
    }
    if (leave < 0) return const LpResult(LpStatus.unbounded, [], 0, 'النموذج غير محدود - ينقص قيد سعة أو طلب');
    final p = t[leave][enter];
    for (var j = 0; j < cols; j++) {
      t[leave][j] /= p;
    }
    for (var i = 0; i <= m; i++) {
      if (i == leave) continue;
      final f = t[i][enter];
      if (f.abs() < eps) continue;
      for (var j = 0; j < cols; j++) {
        t[i][j] -= f * t[leave][j];
      }
    }
    basis[leave] = enter;
  }

  final x = List<double>.filled(n, 0);
  for (var i = 0; i < m; i++) {
    if (basis[i] < n) x[basis[i]] = t[i][cols - 1];
  }
  return LpResult(LpStatus.optimal, x, t[m][cols - 1]);
}

// ---------------------------------------------------------------- Inventory

/// Economic order quantity. Returns null when an input is missing / not positive.
double? eoq({required double? annualDemand, required double? orderCost, required double? holdingCostPerUnit}) {
  if (annualDemand == null || orderCost == null || holdingCostPerUnit == null) return null;
  if (annualDemand <= 0 || orderCost <= 0 || holdingCostPerUnit <= 0) return null;
  return math.sqrt(2 * annualDemand * orderCost / holdingCostPerUnit);
}

double? reorderPoint({required double? dailyUse, required double? leadDays, double safetyStock = 0}) {
  if (dailyUse == null || leadDays == null || dailyUse < 0 || leadDays < 0) return null;
  return dailyUse * leadDays + safetyStock;
}

/// z * sigma(daily use) * sqrt(lead time). Needs at least 5 daily observations.
double? safetyStock({required List<double> dailyUse, required double? leadDays, double z = 1.65}) {
  if (leadDays == null || leadDays <= 0 || dailyUse.length < 5) return null;
  final mean = dailyUse.reduce((a, b) => a + b) / dailyUse.length;
  final v = dailyUse.fold<double>(0, (s, x) => s + (x - mean) * (x - mean)) / (dailyUse.length - 1);
  return z * math.sqrt(v) * math.sqrt(leadDays);
}
