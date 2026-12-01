// Unit tests that run with `flutter test` (no Firebase needed).
import 'package:aerqon/core/auth/roles.dart';
import 'package:aerqon/core/security/app_lock.dart';
import 'package:aerqon/features/einvoice/domain/tax.dart';
import 'package:aerqon/features/hr/domain/punches.dart';
import 'package:aerqon/features/lab/domain/cube.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('invoice totals with VAT and withholding', () {
    const line = InvoiceLine(description: 'C30', qty: 10, unitPrice: 1000, taxes: [TaxRule('T1', 'V009', 14, ''), TaxRule('T4', 'W002', 1, '')]);
    expect(computeTotals([line]).totalAmount, 11300);
  });

  test('cube strength like the lab sheet', () {
    expect(const CubeCalc().strength(882), 399.5);
  });

  test('finance approvers and departments', () {
    expect(StationRole.auditor.canApproveFinance, isTrue);
    expect(StationRole.accountant.canApproveFinance, isFalse);
    expect(StationRole.financeManager.category, RoleCategory.finance);
  });

  test('PIN is stored salted and hashed', () {
    final h = hashPin('salt1', '1234');
    expect(h, isNot(contains('1234')));
    expect(h.length, 64);
    expect(hashPin('salt1', '1234'), h);
    expect(hashPin('salt2', '1234'), isNot(h));
  });

  test('per-person overrides change access', () {
    AccessOverrides.apply({'banks'}, {'customers'});
    expect(StationRole.storekeeper.can('banks'), isTrue);
    expect(StationRole.accountant.can('customers'), isFalse);
    expect(StationRole.generalManager.can('customers'), isTrue);
    AccessOverrides.apply(const {}, const {});
    expect(collectionsOf(['banks']), contains('bankTx'));
  });

  test('fingerprint device logs', () {
    final (p, bad) = parsePunches([
      ['AC-No.', 'Name', 'Time', 'State'],
      ['12', 'Ahmed', '29/11/2026 07:58', 'C/In'],
      ['12', 'Ahmed', '29/11/2026 04:05 PM', 'C/Out'],
      ['7', 'Ali', '2026-11-29 08:10:00', 'C/In'],
      ['', '', 'x', ''],
    ]);
    expect(p.length, 3);
    expect(bad, 1);
    final days = groupPunches(p);
    final ahmed = days.firstWhere((d) => d.deviceId == '12');
    expect(ahmed.checkIn, DateTime(2026, 11, 29, 7, 58));
    expect(ahmed.checkOut, DateTime(2026, 11, 29, 16, 5));
    expect(days.firstWhere((d) => d.deviceId == '7').checkOut, isNull);
    final (sep, _) = parsePunches([['UserID', 'Date', 'Time'], ['5', '2026-11-30', '07:30:00']]);
    expect(sep.single.at, DateTime(2026, 11, 30, 7, 30));
    expect(parseDatLog('  12\t2026-11-29 07:58:12\t1\t0\nbad\n').single.deviceId, '12');
  });
}
