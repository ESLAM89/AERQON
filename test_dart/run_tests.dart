// ignore_for_file: avoid_print
import 'package:aerqon/features/intelligence/domain/analytics.dart';
import 'package:aerqon/features/intelligence/domain/optimizer.dart';

int fails = 0;
void check(String name, bool ok) {
  if (!ok) fails++;
  print('${ok ? 'PASS' : 'FAIL'}  $name');
}

bool near(double? a, double b, [double e = 1e-6]) => a != null && (a - b).abs() < e;

void main() {
  // classic LP: max 3x+5y ; x<=4 ; 2y<=12 ; 3x+2y<=18  => x=2,y=6,z=36
  final r = simplexMax([3, 5], [[1, 0], [0, 2], [3, 2]], [4, 12, 18]);
  check('LP optimal 36', r.status == LpStatus.optimal && near(r.objective, 36) && near(r.x[0], 2) && near(r.x[1], 6));
  check('LP unbounded', simplexMax([1], [[-1]], [5]).status == LpStatus.unbounded);
  check('LP negative rhs invalid', simplexMax([1], [[1]], [-1]).status == LpStatus.invalid);

  check('EOQ', near(eoq(annualDemand: 1000, orderCost: 50, holdingCostPerUnit: 2), 223.6068, 1e-3));
  check('EOQ missing -> null', eoq(annualDemand: 1000, orderCost: null, holdingCostPerUnit: 2) == null);
  check('ROP', near(reorderPoint(dailyUse: 10, leadDays: 3, safetyStock: 5), 35));
  check('SafetyStock needs data', safetyStock(dailyUse: [1, 2], leadDays: 4) == null);
  check('SafetyStock', safetyStock(dailyUse: [10, 12, 8, 11, 9], leadDays: 4) != null);

  final cost = weightedUnitCost(const [PurchaseLine('c', 10, 100), PurchaseLine('c', 30, 200), PurchaseLine('s', 5, 0)]);
  check('weighted cost', near(cost['c'], 175) && !cost.containsKey('s'));

  const mix = Mix('m1', 'C30', 300, [MixComponent('c', 0.35), MixComponent('s', 0.5)]);
  final mc = mixCost(mix, cost, {'c': 'أسمنت', 's': 'رمل'});
  check('mix cost incomplete -> null + missing', mc.perM3 == null && mc.missing.length == 1);
  final full = mixCost(mix, {...cost, 's': 100}, {});
  check('mix cost complete', near(full.perM3, 0.35 * 175 + 50));

  final sales = [
    const SaleLine('a', 'A', 300, 10, 1000),
    const SaleLine('b', 'B', 300, 5, 900),
    const SaleLine('b', 'B', 250, 5, 800), // strength without cost
  ];
  final rows = profitByCustomer(sales, {300: 111.25});
  check('profit rows sorted by contribution', rows.first.key == 'a' && near(rows.first.contribution, 10 * (1000 - 111.25)));
  final b = rows.firstWhere((x) => x.key == 'b');
  check('partial costing flagged', b.partial && near(b.qty, 10) && near(b.costedQty, 5));

  final w = whatIf(sales: sales, mixes: [mix], unitCost: {...cost, 's': 100}, sc: const Scenario(materialPct: {'c': 10}));
  check('what-if cement +10% lowers margin', w.delta < 0);
  final w2 = whatIf(sales: sales, mixes: [mix], unitCost: {...cost, 's': 100}, sc: const Scenario(sellingPricePct: 5));
  check('what-if price +5% raises margin', w2.delta > 0);
  final sens = sensitivity(sales: sales, mixes: [mix], unitCost: {...cost, 's': 100}, names: {});
  check('sensitivity ranks both materials', sens.length == 2 && sens.first.marginChange <= sens.last.marginChange);

  // production plan: 2 mixes, cement stock limits
  const m1 = Mix('a', 'A', 300, [MixComponent('c', 0.4)]);
  const m2 = Mix('b', 'B', 250, [MixComponent('c', 0.3)]);
  final plan = optimizeProduction(
    inputs: const [
      PlanInput(mix: m1, cost: 100, price: 300, demandCap: 100),
      PlanInput(mix: m2, cost: 80, price: 200, demandCap: 100),
    ],
    stock: {'c': 50},
  );
  // contribution/ton cement: A 200/0.4=500, B 120/0.3=400 -> A first up to 100m3 (40t), rest 10t -> B 33.3m3
  check('plan optimal', plan.lp.status == LpStatus.optimal && near(plan.lp.x[0], 100, 1e-4) && near(plan.lp.x[1], 33.3333, 1e-3));
  final unb = optimizeProduction(inputs: const [PlanInput(mix: Mix('z', 'Z', 1, []), cost: 1, price: 2, demandCap: 1e18)], stock: {});
  check('empty-component mix gives a defined status', unb.lp.status == LpStatus.unbounded || unb.lp.status == LpStatus.optimal);

  print(fails == 0 ? 'ALL PASSED' : '$fails FAILED');
}
