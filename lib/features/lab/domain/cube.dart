// Pure Dart: cube compression test calculations. Tested in test_dart/erp_tests.dart.

/// kgf per kN (1 kN = 1000 N, 1 kgf = 9.81 N), the convention used on Egyptian lab sheets.
const kKgfPerKn = 1000 / 9.81;

/// Lab sheets show strength truncated (not rounded) to one decimal: 399.59 -> 399.5.
double trunc1(double v) => (v * 10).truncateToDouble() / 10;

class CubeSample {
  const CubeSample({required this.id, required this.weightG, required this.readingKn});
  final String id;
  final double weightG, readingKn;

  Map<String, dynamic> toJson() => {'id': id, 'weightG': weightG, 'readingKn': readingKn};
  factory CubeSample.fromJson(Map m) => CubeSample(
        id: '${m['id'] ?? ''}',
        weightG: (m['weightG'] as num?)?.toDouble() ?? 0,
        readingKn: (m['readingKn'] as num?)?.toDouble() ?? 0,
      );
}

class CubeCalc {
  const CubeCalc({this.sideCm = 15});
  final double sideCm; // 15 x 15 x 15 cm by default; 10 cm cubes are also used

  double get area => sideCm * sideCm; // cm2
  double get volume => sideCm * sideCm * sideCm; // cm3

  /// kg/cm2, truncated to one decimal.
  double strength(double readingKn) => readingKn <= 0 ? 0 : trunc1(readingKn * kKgfPerKn / area);

  /// gm/cm3, rounded to two decimals.
  double unitWeight(double weightG) => weightG <= 0 ? 0 : double.parse((weightG / volume).toStringAsFixed(2));

  /// Mean of the displayed strengths (one decimal). Cubes with no reading are ignored.
  double average(List<CubeSample> cubes) {
    final s = [for (final c in cubes) if (c.readingKn > 0) strength(c.readingKn)];
    if (s.isEmpty) return 0;
    return double.parse((s.reduce((a, b) => a + b) / s.length).toStringAsFixed(1));
  }

  /// Average as a percentage of the design grade, one decimal.
  double percentage(double average, double grade) => grade <= 0 ? 0 : double.parse((average / grade * 100).toStringAsFixed(1));
}

/// Days between casting and testing.
int cubeAge(DateTime cast, DateTime test) => DateTime(test.year, test.month, test.day).difference(DateTime(cast.year, cast.month, cast.day)).inDays;
