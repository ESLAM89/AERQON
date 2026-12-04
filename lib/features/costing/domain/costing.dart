// Cost of one cubic metre and the daily average-cost sheet.
// Formulas follow the station's Excel workbooks ("اسلام تكاليف" and "تكلفه متوسط انتاجيه المتر").

double _n(Object? v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}'.replaceAll(',', '')) ?? 0;
double _div(double a, double b) => b == 0 ? 0 : a / b;

// ============================================================ Cost of 1 m³ (mix design + running costs)

/// How a material's price is counted: per m³ of loose volume (sand, gravel, water), per ton (cement), per litre (admixture).
enum PriceBasis {
  m3('م³'),
  ton('طن'),
  liter('لتر');

  const PriceBasis(this.labelAr);
  final String labelAr;
  static PriceBasis parse(Object? v) => PriceBasis.values.firstWhere((b) => b.name == v, orElse: () => PriceBasis.m3);
}

class MixLine {
  MixLine({this.name = '', this.weightKg = 0, this.density = 1, this.price = 0, this.basis = PriceBasis.m3});
  String name;
  double weightKg; // kg in one m³ of concrete
  double density; // t/m³ (sand 1.55, gravel 1.45, cement 1.13, water 1, admixture 1.16)
  double price; // per m³ / ton / litre
  PriceBasis basis;

  /// Quantity bought for one m³ of concrete, in the price unit.
  double get qty => switch (basis) {
        PriceBasis.ton => weightKg / 1000,
        PriceBasis.liter => _div(weightKg, density),
        PriceBasis.m3 => _div(weightKg, density) / 1000,
      };
  double get cost => qty * price;

  Map<String, Object> toMap() => {'name': name, 'weightKg': weightKg, 'density': density, 'price': price, 'basis': basis.name};
  factory MixLine.from(Map m) =>
      MixLine(name: '${m['name'] ?? ''}', weightKg: _n(m['weightKg']), density: _n(m['density']), price: _n(m['price']), basis: PriceBasis.parse(m['basis']));
}

class CostItem {
  CostItem([this.name = '', this.amount = 0]);
  String name;
  double amount;
  Map<String, Object> toMap() => {'name': name, 'amount': amount};
  factory CostItem.from(Map m) => CostItem('${m['name'] ?? ''}', _n(m['amount']));
}

class CostModel {
  CostModel({required this.mix, required this.running, this.margin = 0, this.depreciation = 0, this.concreteDensity = 2.4});
  List<MixLine> mix;
  List<CostItem> running; // running cost per m³ (maintenance, salaries, diesel, transport, pumping...)
  double margin, depreciation, concreteDensity;

  double get materialsCost => mix.fold(0, (a, l) => a + l.cost);
  double get runningCost => running.fold(0, (a, i) => a + i.amount);
  double get totalCost => materialsCost + runningCost + depreciation;
  double get sellingPrice => totalCost + margin;
  double get concreteWeightKg => mix.fold(0, (a, l) => a + l.weightKg);

  /// Volume the mix really gives (weight ÷ concrete density): below 1 means the recipe is short.
  double get yieldM3 => _div(concreteWeightKg, concreteDensity) / 1000;

  Map<String, Object> toMap() => {
        'mix': [for (final l in mix) l.toMap()],
        'running': [for (final i in running) i.toMap()],
        'margin': margin,
        'depreciation': depreciation,
        'concreteDensity': concreteDensity,
      };

  factory CostModel.from(Map<String, dynamic>? m) {
    if (m == null || m['mix'] == null) return CostModel.template();
    return CostModel(
      mix: [for (final e in (m['mix'] as List)) MixLine.from(e as Map)],
      running: [for (final e in (m['running'] as List? ?? const [])) CostItem.from(e as Map)],
      margin: _n(m['margin']),
      depreciation: _n(m['depreciation']),
      concreteDensity: _n(m['concreteDensity']) == 0 ? 2.4 : _n(m['concreteDensity']),
    );
  }

  /// Starting values copied from the station's workbook.
  factory CostModel.template() => CostModel(
        mix: [
          MixLine(name: 'رمل', weightKg: 720, density: 1.55, price: 100),
          MixLine(name: 'سن 1', weightKg: 1150, density: 1.45, price: 320),
          MixLine(name: 'سن 2', weightKg: 0, density: 1.45, price: 320),
          MixLine(name: 'أسمنت', weightKg: 250, density: 1.13, price: 3850, basis: PriceBasis.ton),
          MixLine(name: 'مياه', weightKg: 200, density: 1, price: 75),
          MixLine(name: 'مادة إضافة', weightKg: 2, density: 1.16, price: 25, basis: PriceBasis.liter),
        ],
        running: [
          CostItem('صيانة', 20),
          CostItem('مرتبات', 65),
          CostItem('حراسة وسكن', 6),
          CostItem('سيارات خدمة', 7),
          CostItem('محطة', 60),
          CostItem('إهلاك خامات', 10),
          CostItem('لودر', 18),
          CostItem('سولار', 60),
          CostItem('نقل', 70),
          CostItem('ضخ', 70),
        ],
        margin: 150,
      );
}

// ============================================================ Daily average cost of 1 m³

class MixerRow {
  MixerRow({this.driver = '', this.dieselL = 0, this.rent = 0, this.hours = '', this.trips = 0, this.m3 = 0});
  String driver, hours;
  double dieselL, rent, trips, m3;
  double cost(double dieselPrice) => dieselL * dieselPrice + rent;
  Map<String, Object> toMap() => {'driver': driver, 'dieselL': dieselL, 'rent': rent, 'hours': hours, 'trips': trips, 'm3': m3};
  factory MixerRow.from(Map m) => MixerRow(
      driver: '${m['driver'] ?? ''}', dieselL: _n(m['dieselL']), rent: _n(m['rent']), hours: '${m['hours'] ?? ''}', trips: _n(m['trips']), m3: _n(m['m3']));
}

class PumpRow {
  PumpRow({this.name = '', this.dieselL = 0, this.m3 = 0, this.rent = 0});
  String name;
  double dieselL, m3, rent;
  double cost(double dieselPrice) => dieselL * dieselPrice + rent;
  Map<String, Object> toMap() => {'name': name, 'dieselL': dieselL, 'm3': m3, 'rent': rent};
  factory PumpRow.from(Map m) => PumpRow(name: '${m['name'] ?? ''}', dieselL: _n(m['dieselL']), m3: _n(m['m3']), rent: _n(m['rent']));
}

/// Loader, service car, generator...: only their diesel is a daily cost.
class EquipRow {
  EquipRow({this.name = '', this.hours = '', this.dieselL = 0});
  String name, hours;
  double dieselL;
  Map<String, Object> toMap() => {'name': name, 'hours': hours, 'dieselL': dieselL};
  factory EquipRow.from(Map m) => EquipRow(name: '${m['name'] ?? ''}', hours: '${m['hours'] ?? ''}', dieselL: _n(m['dieselL']));
}

class MaterialRow {
  MaterialRow({this.name = '', this.price = 0, this.qty = 0});
  String name;
  double price, qty;
  double get total => price * qty;
  Map<String, Object> toMap() => {'name': name, 'price': price, 'qty': qty};
  factory MaterialRow.from(Map m) => MaterialRow(name: '${m['name'] ?? ''}', price: _n(m['price']), qty: _n(m['qty']));
}

class SaleRow {
  SaleRow({this.customer = '', this.qty = 0, this.price = 0});
  String customer;
  double qty, price;
  double get total => qty * price;
  Map<String, Object> toMap() => {'customer': customer, 'qty': qty, 'price': price};
  factory SaleRow.from(Map m) => SaleRow(customer: '${m['customer'] ?? ''}', qty: _n(m['qty']), price: _n(m['price']));
}

class DailyCost {
  DailyCost({
    this.dieselPrice = 21.25,
    this.daysPerMonth = 30,
    required this.mixers,
    required this.pumps,
    required this.equipment,
    required this.monthly,
    required this.daily,
    required this.materials,
    required this.sales,
  });
  double dieselPrice, daysPerMonth;
  List<MixerRow> mixers;
  List<PumpRow> pumps;
  List<EquipRow> equipment;
  List<CostItem> monthly; // monthly amounts, charged per day (÷ days per month)
  List<CostItem> daily; // amounts of this day (trips fee, petty cash...)
  List<MaterialRow> materials;
  List<SaleRow> sales;

  double get mixersCost => mixers.fold(0, (a, r) => a + r.cost(dieselPrice));
  double get mixersM3 => mixers.fold(0, (a, r) => a + r.m3);
  double get mixersTrips => mixers.fold(0, (a, r) => a + r.trips);
  double get pumpsCost => pumps.fold(0, (a, r) => a + r.cost(dieselPrice));
  double get pumpsM3 => pumps.fold(0, (a, r) => a + r.m3);
  double get equipmentCost => equipment.fold(0, (a, r) => a + r.dieselL * dieselPrice);
  double get fixedPerDay => monthly.fold(0, (a, i) => a + _div(i.amount, daysPerMonth));
  double get dailyItems => daily.fold(0, (a, i) => a + i.amount);
  double get otherCost => equipmentCost + fixedPerDay + dailyItems;
  double get materialsCost => materials.fold(0, (a, r) => a + r.total);

  double get salesQty => sales.fold(0, (a, r) => a + r.qty);
  double get salesValue => sales.fold(0, (a, r) => a + r.total);

  /// The day's production: sold m³, or the mixers' m³ when no sale was entered.
  double get production => salesQty > 0 ? salesQty : mixersM3;

  double get mixersPerM3 => _div(mixersCost, mixersM3 > 0 ? mixersM3 : production);
  double get pumpsPerM3 => _div(pumpsCost, pumpsM3);
  double get otherPerM3 => _div(otherCost, production);
  double get materialsPerM3 => _div(materialsCost, production);
  double get costPerM3 => materialsPerM3 + pumpsPerM3 + mixersPerM3 + otherPerM3;
  double get avgPrice => _div(salesValue, salesQty);

  double get totalExpenses => materialsCost + pumpsCost + mixersCost + otherCost;
  double get netProfit => salesValue - totalExpenses;

  Map<String, Object> toMap() => {
        'dieselPrice': dieselPrice,
        'daysPerMonth': daysPerMonth,
        'mixers': [for (final r in mixers) r.toMap()],
        'pumps': [for (final r in pumps) r.toMap()],
        'equipment': [for (final r in equipment) r.toMap()],
        'monthly': [for (final r in monthly) r.toMap()],
        'daily': [for (final r in daily) r.toMap()],
        'materials': [for (final r in materials) r.toMap()],
        'sales': [for (final r in sales) r.toMap()],
        'costPerM3': costPerM3,
        'salesValue': salesValue,
        'production': production,
        'netProfit': netProfit,
      };

  static List<T> _list<T>(Object? v, T Function(Map) f) => [for (final e in (v as List?) ?? const []) if (e is Map) f(e)];

  factory DailyCost.from(Map<String, dynamic> m) => DailyCost(
        dieselPrice: _n(m['dieselPrice']),
        daysPerMonth: _n(m['daysPerMonth']) == 0 ? 30 : _n(m['daysPerMonth']),
        mixers: _list(m['mixers'], MixerRow.from),
        pumps: _list(m['pumps'], PumpRow.from),
        equipment: _list(m['equipment'], EquipRow.from),
        monthly: _list(m['monthly'], CostItem.from),
        daily: _list(m['daily'], CostItem.from),
        materials: _list(m['materials'], MaterialRow.from),
        sales: _list(m['sales'], SaleRow.from),
      );

  /// A new day: fixed costs, diesel price, equipment and material prices carried from the last saved day
  /// (or the workbook's defaults); quantities start at zero.
  factory DailyCost.newDay([DailyCost? last]) => DailyCost(
        dieselPrice: last?.dieselPrice ?? 21.25,
        daysPerMonth: last?.daysPerMonth ?? 30,
        mixers: [],
        pumps: [for (final p in last?.pumps ?? [PumpRow(name: 'مضخة')]) PumpRow(name: p.name, rent: p.rent)],
        equipment: [for (final e in last?.equipment ?? [EquipRow(name: 'لودر'), EquipRow(name: 'سيارة خدمات'), EquipRow(name: 'مولد المحطة')]) EquipRow(name: e.name)],
        monthly: [
          for (final i in last?.monthly ??
              [
                CostItem('رواتب الموظفين', 230000),
                CostItem('إيجار أرض المحطة', 180000),
                CostItem('إيجار سكن الموظفين', 14000),
                CostItem('إيجار مكتب الإدارة', 8000),
                CostItem('صيانة المحطة والمعدات', 25000),
                CostItem('إيجار سيارة خدمات', 35000),
              ])
            CostItem(i.name, i.amount),
        ],
        daily: [for (final i in last?.daily ?? [CostItem('تربات اليوم'), CostItem('مصروفات نثرية')]) CostItem(i.name)],
        materials: [
          for (final r in last?.materials ??
              [
                MaterialRow(name: 'سن 1'),
                MaterialRow(name: 'سن 2'),
                MaterialRow(name: 'رمل'),
                MaterialRow(name: 'أسمنت'),
                MaterialRow(name: 'مادة إضافة'),
                MaterialRow(name: 'مياه'),
              ])
            MaterialRow(name: r.name, price: r.price),
        ],
        sales: [],
      );
}
