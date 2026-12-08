import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/auth/data/auth_repository.dart';

/// Collections whose documents belong to one branch (stamped with `branchId` on create).
/// Master data (customers, suppliers, materials, employees, equipment, banks...) is company-wide.
const kBranchScoped = {
  'pours', 'tickets', 'treasury', 'expenses', 'cheques', 'purchases', 'materialIssues', 'fuel',
  'maintenance', 'attendance', 'invoices', 'pumpBookings', 'concreteTests', 'customerPayments',
  'supplierPayments', 'bankTx', 'quotations', 'concreteExchange',
};

class BranchRef {
  const BranchRef(this.id, this.name);
  final String id, name;
}

/// Active branch of the selected company; null = all branches (consolidated view).
/// Remembered per company on the device.
/// Branches are now independent stations (see features/company/independent_branches.dart): each one has its
/// own data, so there is no in-station branch filter any more. Kept (always null) for the code that reads it;
/// a filter remembered on the device from older versions is cleared.
class BranchController extends Notifier<BranchRef?> {
  @override
  BranchRef? build() {
    final t = ref.watch(selectedTenantProvider);
    if (t != null) {
      SharedPreferences.getInstance().then((p) => p.remove('branch_${t.tenantId}'));
    }
    return null;
  }

  Future<void> select(BranchRef? b) async {}
}

final selectedBranchProvider = NotifierProvider<BranchController, BranchRef?>(BranchController.new);
