import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/costing/costing_pages.dart';
import '../../features/accounting/accounting_pages.dart';
import '../../features/batching/batching_pages.dart';
import '../../features/exchange/exchange_pages.dart';
import '../../features/admin/users_page.dart';
import '../../features/auth/data/auth_repository.dart';
import '../../features/auth/presentation/forgot_password_page.dart';
import '../../features/auth/presentation/login_page.dart';
import '../../features/auth/presentation/no_access_page.dart';
import '../../features/auth/presentation/role_picker_page.dart';
import '../../features/auth/presentation/signup_page.dart';
import '../../features/auth/presentation/splash_page.dart';
import '../../features/auth/presentation/station_picker_page.dart';
import '../../features/dashboard/presentation/dashboard_page.dart';
import '../../features/finance/finance_pages.dart';
import '../../features/hr/hr_pages.dart';
import '../../features/inventory/inventory_pages.dart';
import '../../features/dashboard/presentation/more_page.dart';
import '../../features/home/apps_page.dart';
import '../../features/company/backups_page.dart';
import '../../features/account/account_page.dart';
import '../import/import_page.dart';
import '../../features/platform/platform_admin.dart';
import '../../features/updates/updates.dart';
import '../../features/audit/change_requests.dart';
import '../../features/notifications/notifications.dart';
import '../../features/reports/daily_summary_page.dart';
import '../../features/reports/statements_pages.dart';
import '../../features/inventory/stock_count.dart';
import '../../features/operations/work_orders.dart';
import '../../features/lab/cube_report_pages.dart';
import '../../features/sales/quotation_pages.dart';
import '../../features/banking/presentation/banks_pages.dart';
import '../../features/company/company_pages.dart';
import '../../features/einvoice/presentation/invoices_pages.dart';
import '../../features/einvoice/presentation/vat_page.dart';
import '../../features/intelligence/presentation/intelligence_page.dart';
import '../../features/modules/module_pages.dart';
import '../../features/reports/finance_report_page.dart';
import '../../features/license/subscription_page.dart';
import '../auth/live_access.dart';
import '../auth/roles.dart';
import '../config/app_config.dart';
import '../security/app_lock.dart';
import '../license/license.dart';
import '../../features/operations/production_page.dart';

class Routes {
  static const splash = '/splash';
  static const login = '/login';
  static const forgot = '/forgot';
  static const signup = '/signup';
  static const stations = '/stations';
  static const role = '/role';
  static const noAccess = '/no-access';
  static const dashboard = '/dashboard';
}

/// First path segment -> module key checked with StationRole.can().
const _moduleOf = {
  'execution': 'execution',
  'customers': 'customers',
  'suppliers': 'suppliers',
  'treasury': 'treasury',
  'warehouse': 'warehouse',
  'equipment': 'equipment',
  'employees': 'hr',
  'attendance': 'hr',
  'payroll': 'hr',
  'advances': 'hr',
  'leaves': 'hr',
  'users': 'users',
  'expenses': 'expenses',
  'cheques': 'cheques',
  'quotations': 'quotations',
  'lab': 'lab',
  'mixes': 'lab',
  'pumps': 'pumps',
  'reports': 'reports',
  'intelligence': 'intelligence',
  'recommendations': 'intelligence',
  'banks': 'banks',
  'invoices': 'invoices',
  'tax': 'tax',
  'branches': 'branches',
  'company': 'company',
  'documents': 'documents',
  'approvals': 'approvals',
  'daily-summary': 'dailySummary',
  'work-orders': 'workOrders',
  'stock-count': 'stockCount',
  'costing': 'costing',
  'accounting': 'accounting',
  'batching': 'batching',
  'exchange': 'exchange',
  'audit-log': 'approvals',
  'backups': 'company',
};

/// Keeps the branded splash on screen for a minimum time.
final splashDoneProvider =
    FutureProvider<bool>((ref) => Future.delayed(const Duration(milliseconds: 2600), () => true));

class _RouterRefresh extends ChangeNotifier {
  _RouterRefresh(Ref ref) {
    ref.listen(splashDoneProvider, (_, __) => notifyListeners());
    ref.listen(authStateProvider, (_, __) => notifyListeners());
    ref.listen(membershipsProvider, (_, __) => notifyListeners());
    ref.listen(selectedTenantProvider, (_, t) {
      AccessOverrides.apply(t?.allowModules ?? const {}, t?.denyModules ?? const {});
      notifyListeners();
    });
    ref.listen(activeRoleProvider, (_, __) => notifyListeners());
    ref.listen(licenseProvider, (_, __) => notifyListeners());
    ref.listen(isPlatformAdminProvider, (_, __) => notifyListeners());
    ref.listen(liveAccessProvider, (_, __) => notifyListeners());
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _RouterRefresh(ref);
  GoRoute r(String path, Widget Function() b) => GoRoute(path: path, builder: (_, __) => b());
  GoRoute rp(String path, Widget Function(String id) b) =>
      GoRoute(path: path, builder: (_, s) => b(s.pathParameters['id']!));

  return GoRouter(
    initialLocation: Routes.splash,
    refreshListenable: refresh,
    redirect: (context, state) {
      final loc = state.matchedLocation;
      if (ref.read(splashDoneProvider).isLoading) return Routes.splash;
      final auth = ref.read(authStateProvider);
      if (auth.isLoading) return Routes.splash;

      if (auth.valueOrNull == null) {
        return (loc == Routes.login || loc == Routes.forgot || loc == Routes.signup) ? null : Routes.login;
      }
      // deleting the account works with or without a company and with an expired plan
      if (loc == '/account') return null;
      // the platform developer manages every company without being a member of it
      if (loc.startsWith('/platform') && ref.read(isPlatformAdminProvider).valueOrNull == true) return null;
      final memberships = ref.read(membershipsProvider);
      if (memberships.isLoading) return Routes.splash;
      if (memberships.hasError || (memberships.valueOrNull ?? []).isEmpty) {
        return loc == Routes.noAccess ? null : Routes.noAccess;
      }
      if (ref.read(selectedTenantProvider) == null) return loc == Routes.stations ? null : Routes.stations;

      final role = ref.read(activeRoleProvider);
      if (role == null) return loc == Routes.role ? null : Routes.role;

      const entry = {Routes.splash, Routes.login, Routes.forgot, Routes.signup, Routes.stations, Routes.role, Routes.noAccess};
      if (entry.contains(loc)) return ref.read(licenseProvider).active ? Routes.dashboard : '/subscription';
      final parts = loc.split('/');
      final module = parts.length > 1 ? _moduleOf[parts[1]] : null;
      final lic = ref.read(licenseProvider);
      if (!lic.active) return const {'/subscription', '/updates', '/backups'}.contains(loc) ? null : '/subscription';
      if (module != null && !role.can(module)) return Routes.dashboard;
      if (module != null && !lic.has(kModuleFeature[module])) return '/subscription';
      return null;
    },
    routes: [
      r(Routes.splash, () => const SplashPage()),
      r(Routes.login, () => const LoginPage()),
      r(Routes.forgot, () => const ForgotPasswordPage()),
      r(Routes.signup, () => const SignupPage()),
      r(Routes.stations, () => const StationPickerPage()),
      r(Routes.role, () => const RolePickerPage()),
      r(Routes.noAccess, () => const NoAccessPage()),
      r(Routes.dashboard, () => const DashboardPage()),
      r('/more', () => const MorePage()),
      r('/account', () => const AccountPage()),
      r('/import', () => const ImportHubPage()),
      rp('/import/:id', (id) => ImportPage(id)),
      r('/apps', () => const AppsPage()),
      r('/security', () => const AppLockSettingsPage()),
      r('/platform', () => const PlatformPage()),
      rp('/platform/:id', (id) => PlatformStationPage(id)),
      r('/notifications', () => const NotificationsPage()),
      r('/approvals', () => const ApprovalsPage()),
      r('/daily-summary', () => const DailySummaryPage()),
      r('/costing/m3', () => const CostCalculatorPage()),
      r('/costing/daily', () => const DailyCostPage()),
      r('/audit-log', () => const AuditLogPage()),
      r('/batching', () => const BatchingPage()),
      r('/exchange', () => const ExchangePage()),
      rp('/exchange/:id', (id) => ExchangeStatementPage(id)),
      r('/accounting/journal', () => const AccountingPage(view: 0)),
      r('/accounting/ledger', () => const AccountingPage(view: 1)),
      r('/accounting/trial', () => const AccountingPage(view: 2)),
      r('/accounting/income', () => const AccountingPage(view: 3)),
      r('/accounting/balance', () => const AccountingPage(view: 4)),
      r('/work-orders', () => const WorkOrdersPage()),
      r('/work-orders/new', () => const WorkOrderPage()),
      rp('/work-orders/:id', (id) => WorkOrderPage(id: id)),
      r('/stock-count', () => const StockCountsPage()),
      r('/stock-count/new', () => const StockCountPage()),
      rp('/stock-count/:id', (id) => StockCountPage(id: id)),
      r('/banks', () => const BanksPage()),
      rp('/banks/:id', (id) => BankAccountPage(id)),
      GoRoute(path: '/banks/:id/reconcile', builder: (_, s) => ReconcilePage(s.pathParameters['id']!)),
      GoRoute(path: '/invoices', builder: (_, s) => InvoicesPage(etaFocus: s.uri.queryParameters['eta'] == '1')),
      GoRoute(path: '/invoices/new', builder: (_, s) => InvoiceEditorPage(creditFor: s.uri.queryParameters['credit'])),
      rp('/invoices/:id', (id) => InvoiceDetailPage(id)),
      r('/tax/vat', () => const VatReturnPage()),
      r('/company', () => const CompanyPage()),
      r('/branches', () => const BranchesPage()),
      r('/documents', () => const DocumentsPage()),
      r('/subscription', () => const SubscriptionPage()),
      r('/backups', () => const BackupsPage()),
      r('/updates', () => const UpdatesPage()),
      r('/execution', () => const ProductionPage()),
      r('/customers', () => const CustomersPage()),
      rp('/customers/:id', (id) => CustomerDetailPage(id)),
      r('/suppliers', () => const SuppliersPage()),
      rp('/suppliers/:id', (id) => SupplierDetailPage(id)),
      r('/treasury', () => const TreasuryPage()),
      r('/warehouse', () => const WarehousePage()),
      r('/equipment', () => const EquipmentPage()),
      rp('/equipment/:id', (id) => EquipmentDetailPage(id)),
      r('/employees', () => const EmployeesPage()),
      r('/attendance', () => const AttendancePage()),
      r('/payroll', () => const PayrollPage()),
      r('/advances', () => const AdvancesPage()),
      r('/leaves', () => const LeavesPage()),
      r('/users', () => const UsersPage()),
      r('/expenses', () => const ExpensesPage()),
      r('/cheques', () => const ChequesPage()),
      r('/quotations', () => const QuotationsPage()),
      r('/quotations/new', () => const QuotationEditorPage()),
      rp('/quotations/:id', (id) => QuotationEditorPage(id: id)),
      r('/lab/reports', () => const CubeReportsPage()),
      r('/lab/reports/new', () => const CubeReportEditorPage()),
      rp('/lab/reports/:id', (id) => CubeReportEditorPage(id: id)),
      r('/lab', () => const LabPage()),
      r('/mixes', () => const MixesPage()),
      r('/pumps', () => const PumpsPage()),
      r('/reports', () => const FinanceReportPage()),
      r('/reports/customers', () => const CustomerBalancesPage()),
      r('/reports/monthly', () => const MonthlyStatementPage()),
      r('/intelligence', () => const IntelligencePage()),
      r('/recommendations', () => const RecommendationsPage()),
    ],
  );
});
