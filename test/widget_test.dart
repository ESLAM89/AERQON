// Unit tests that run with `flutter test` (no Firebase needed).
import 'package:aerqon/core/auth/roles.dart';
import 'package:aerqon/core/security/app_lock.dart';
import 'package:aerqon/features/einvoice/domain/tax.dart';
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
}
