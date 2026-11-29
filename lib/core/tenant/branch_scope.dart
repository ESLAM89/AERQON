import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/auth/data/auth_repository.dart';

/// Collections whose documents belong to one branch (stamped with `branchId` on create).
/// Master data (customers, suppliers, materials, employees, equipment, banks...) is company-wide.
const kBranchScoped = {
  'pours', 'tickets', 'treasury', 'expenses', 'cheques', 'purchases', 'materialIssues', 'fuel',
  'maintenance', 'attendance', 'invoices', 'pumpBookings', 'concreteTests', 'customerPayments',
  'supplierPayments', 'bankTx', 'quotations',
};

class BranchRef {
  const BranchRef(this.id, this.name);
  final String id, name;
}

/// Active branch of the selected company; null = all branches (consolidated view).
/// Remembered per company on the device.
class BranchController extends Notifier<BranchRef?> {
  String get _key => 'branch_${ref.read(selectedTenantProvider)?.tenantId ?? ''}';

  @override
  BranchRef? build() {
    final t = ref.watch(selectedTenantProvider);
    if (t == null) return null;
    SharedPreferences.getInstance().then((p) {
      final v = p.getStringList(_key);
      if (v != null && v.length == 2 && state == null) state = BranchRef(v[0], v[1]);
    });
    return null;
  }

  Future<void> select(BranchRef? b) async {
    state = b;
    final p = await SharedPreferences.getInstance();
    if (b == null) {
      await p.remove(_key);
    } else {
      await p.setStringList(_key, [b.id, b.name]);
    }
  }
}

final selectedBranchProvider = NotifierProvider<BranchController, BranchRef?>(BranchController.new);
