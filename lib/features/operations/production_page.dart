import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../core/data/entity_repo.dart';
import '../../core/export/export_service.dart';
import '../../core/export/export_table.dart';
import '../../core/license/license.dart';
import '../../core/theme/app_colors.dart';
import '../../core/util/fmt.dart';
import '../../core/widgets/app_widgets.dart';
import '../auth/data/auth_repository.dart';
import '../notifications/notifications.dart';
import 'operations_repository.dart';

class ProductionPage extends ConsumerStatefulWidget {
  const ProductionPage({super.key});
  @override
  ConsumerState<ProductionPage> createState() => _ProductionPageState();
}

class _ProductionPageState extends ConsumerState<ProductionPage> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this)..addListener(() => setState(() {}));
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canWrite = ref.watch(activeRoleProvider)?.canWriteProduction ?? false;
    final wide = isWide(context);
    final ticketsUsed = ref.watch(ticketCountUpToProvider(ref.watch(licenseProvider).maxTickets)).valueOrNull ?? 0;
    final pours = ref.watch(poursProvider).valueOrNull ?? const <Pour>[];
    final tickets = ref.watch(ticketsOfMonthProvider(_month)).valueOrNull ?? const <Ticket>[];
    final company = ref.watch(companyProvider)?.s('legalName') ?? '';
    ExportTable table() => _tabs.index == 0
        ? ExportTable(
            title: 'الصبات',
            company: company,
            columns: const [ExportColumn('العميل'), ExportColumn('الموقع'), ExportColumn('الطريقة'), ExportColumn('الجهد', numeric: true),
              ExportColumn('المطلوب م³', numeric: true), ExportColumn('المورّد م³', numeric: true), ExportColumn('سعر المتر', numeric: true), ExportColumn('الحالة')],
            rows: [for (final p in pours) [p.customerName, p.site, methodAr(p.method), p.strength, p.requiredQty, p.deliveredQty, p.pricePerM3, p.status.labelAr]],
            totals: ['الإجمالي', null, null, null, pours.fold<double>(0, (a, p) => a + p.requiredQty), pours.fold<double>(0, (a, p) => a + p.deliveredQty), null, null],
          )
        : ExportTable(
            title: 'البونات - شهر ${_month.month}/${_month.year}',
            company: company,
            columns: const [ExportColumn('رقم البون'), ExportColumn('التاريخ'), ExportColumn('العميل'), ExportColumn('الموقع'), ExportColumn('السائق'),
              ExportColumn('السيارة'), ExportColumn('الكمية م³', numeric: true), ExportColumn('الجهد', numeric: true), ExportColumn('الحالة')],
            rows: [for (final t in tickets) [t.ticketNo, t.createdAt, t.customerName, t.site, t.driverName, t.truckNo, t.qty, t.strength, t.status == 'onTrip' ? 'في الطريق' : 'تم التسليم']],
            totals: ['الإجمالي', null, null, null, null, null, tickets.fold<double>(0, (a, t) => a + t.qty), null, null],
          );
    final scaffold = Scaffold(
      appBar: AppBar(
        title: const Text('الإنتاج والصبات'),
        actions: [ExportButton(category: 'الإنتاج', table: table), const BranchSwitcher(dense: true), const SizedBox(width: 8)],
        bottom: TabBar(
          controller: _tabs,
          indicatorColor: AppColors.gold,
          labelColor: AppColors.blue,
          unselectedLabelColor: AppColors.muted,
          tabs: const [Tab(text: 'الصبات'), Tab(text: 'البونات')],
        ),
      ),
      bottomNavigationBar: wide ? null : const AppBottomNav(current: 2),
      body: Container(
        color: AppColors.bg,
        child: Column(children: [
          Expanded(child: TabBarView(controller: _tabs, children: [_PoursTab(canWrite), _TicketsTab(canWrite, _month, (m) => setState(() => _month = m))])),
          if (canWrite)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: PFilledButton(
                  onPressed: () {
                    if (_tabs.index == 1 &&
                        ref.read(licenseProvider).capReached(ticketsUsed)) {
                      showDialog<void>(
                        context: context,
                        builder: (_) => AlertDialog(
                          title: const Text('وصلت لحد النسخة التجريبية'),
                          content: const Text('تم استخدام كل البونات المسموحة. فعّل الاشتراك لمتابعة العمل - بياناتك محفوظة.'),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(context), child: const Text('لاحقاً')),
                            PFilledButton(
                              onPressed: () {
                                Navigator.pop(context);
                                context.push('/subscription');
                              },
                              child: const Text('تفعيل الاشتراك'),
                            ),
                          ],
                        ),
                      );
                      return;
                    }
                    showSheet(context, _tabs.index == 0 ? const _PourForm() : const _TicketForm());
                  },
                  child: Text(_tabs.index == 0 ? '+ صبة جديدة' : '+ بون جديد'),
                ),
              ),
            ),
        ]),
      ),
    );
    if (!wide) return scaffold;
    return Row(children: [const ErpSidebar(), VerticalDivider(width: 1, color: AppColors.border), Expanded(child: scaffold)]);
  }
}

class _PoursTab extends ConsumerWidget {
  const _PoursTab(this.canWrite);
  final bool canWrite;
  @override
  Widget build(BuildContext context, WidgetRef ref) => ref.watch(poursProvider).when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e', textDirection: TextDirection.ltr)),
        data: (list) => list.isEmpty
            ? const EmptyState(icon: Icons.construction_outlined, text: 'لا توجد صبات بعد')
            : ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: list.length,
                itemBuilder: (_, i) {
                  final p = list[i];
                  return Appear(
                    index: i,
                    child: Panel(
                      accent: p.status == PourStatus.finished ? AppColors.success : (p.status == PourStatus.running ? AppColors.blue : AppColors.warning),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Expanded(child: Text(p.customerName, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
                          Pill(p.status.labelAr, p.status == PourStatus.finished ? AppColors.success : (p.status == PourStatus.running ? AppColors.blue : AppColors.warning)),
                          if (canWrite)
                            PopupMenuButton<PourStatus>(
                              onSelected: (s) async {
                                await ref.read(operationsRepoProvider).setPourStatus(p.id, s);
                                if (s == PourStatus.finished) {
                                  ref.read(notificationsRepoProvider).notify(
                                        NotifType.pourFinished,
                                        'انتهاء صبة ${p.customerName}',
                                        '${p.site} - تم توريد ${money(p.deliveredQty)} من ${money(p.requiredQty)} م³',
                                        route: '/execution',
                                        roles: [...kManagers, 'accountant', 'financeManager', 'execution'],
                                      );
                                }
                              },
                              itemBuilder: (_) => [for (final s in PourStatus.values) PopupMenuItem(value: s, child: Text(s.labelAr))],
                            ),
                        ]),
                        Text('الموقع: ${p.site}'),
                        Text('${p.strength.toStringAsFixed(0)} كجم/سم² - أسمنت ${p.cementContent.toStringAsFixed(0)} - ${methodAr(p.method)} - ${p.materialType}'),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            minHeight: 8,
                            value: p.requiredQty == 0 ? 0 : (p.deliveredQty / p.requiredQty).clamp(0, 1).toDouble(),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text('المسلّم ${money(p.deliveredQty)} من ${money(p.requiredQty)} م³'),
                      ]),
                    ),
                  );
                },
              ),
      );
}

class _TicketsTab extends ConsumerWidget {
  const _TicketsTab(this.canWrite, this.month, this.onMonth);
  final bool canWrite;
  final DateTime month;
  final ValueChanged<DateTime> onMonth;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fmt = DateFormat('yyyy/MM/dd  HH:mm', 'en_US');
    final body = ref.watch(ticketsOfMonthProvider(month)).when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('$e', textDirection: TextDirection.ltr)),
          data: (list) => list.isEmpty
              ? const EmptyState(icon: Icons.receipt_long_outlined, text: 'لا توجد بونات في الشهر ده')
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: list.length,
                  itemBuilder: (_, i) {
                    final t = list[i];
                    final onTrip = t.status == 'onTrip';
                    return Appear(
                      index: i,
                      child: Panel(
                        accent: onTrip ? AppColors.warning : AppColors.success,
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Expanded(child: Text('بون ${t.ticketNo}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
                            Pill(onTrip ? 'في الطريق' : 'تم التسليم', onTrip ? AppColors.warning : AppColors.success),
                          ]),
                          Text(fmt.format(t.createdAt), textDirection: TextDirection.ltr),
                          Text('${t.customerName} - ${t.site}'),
                          Text('${t.strength.toStringAsFixed(0)} كجم/سم² - أسمنت ${t.cementContent.toStringAsFixed(0)} - ${methodAr(t.method)} - ${t.materialType}'),
                          Text('الكمية ${money(t.qty)} | السابقة ${money(t.prevQty)} | المسلّم كله ${money(t.totalDelivered)} م³'),
                          Text('السائق: ${t.driverName} - عربية ${t.truckNo}'),
                          if (t.edits > 0) Text('معدّل ${t.edits} مرة', style: const TextStyle(fontSize: 11, color: AppColors.warning)),
                          if (canWrite)
                            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                              TextButton.icon(
                                onPressed: () => showSheet(context, TicketEditSheet(t)),
                                icon: const Icon(Icons.edit_outlined, size: 18),
                                label: const Text('تعديل'),
                              ),
                              if (onTrip)
                                TextButton(onPressed: () => ref.read(operationsRepoProvider).markDelivered(t.id), child: const Text('تم التسليم')),
                            ]),
                        ]),
                      ),
                    );
                  },
                ),
        );
    return Column(children: [
      MonthSwitcher(month: month, onChanged: onMonth),
      Expanded(child: body),
    ]);
  }
}

class _PourForm extends ConsumerStatefulWidget {
  const _PourForm();
  @override
  ConsumerState<_PourForm> createState() => _PourFormState();
}

class _PourFormState extends ConsumerState<_PourForm> {
  final _site = TextEditingController();
  final _strength = TextEditingController();
  final _cement = TextEditingController();
  final _qty = TextEditingController();
  final _price = TextEditingController();
  final _material = TextEditingController(text: 'خرسانة جاهزة');
  String _method = 'pump';
  String? _customerId;
  String? _mixId;

  @override
  void dispose() {
    for (final c in [_site, _strength, _cement, _qty, _price, _material]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final customers = ref.watch(docsProvider('customers')).valueOrNull ?? const <Doc>[];
    final mixes = ref.watch(docsProvider('mixDesigns')).valueOrNull ?? const <Doc>[];
    List<MixPart> partsOf(Doc m) => [
          for (final i in [1, 2, 3, 4])
            if (m.s('m$i').isNotEmpty && m.n('q$i') > 0) MixPart(m.s('m$i'), m.s('m${i}Name'), m.n('q$i')),
        ];
    final mix = mixes.where((m) => m.id == _mixId).firstOrNull;
    return SheetForm(
      title: 'صبة جديدة',
      onSave: () {
        final c = customers.firstWhere((x) => x.id == _customerId);
        return ref.read(operationsRepoProvider).addPour(
              customerId: c.id,
              customerName: c.s('name'),
              site: _site.text.trim(),
              strength: parseNum(_strength.text)!,
              cementContent: parseNum(_cement.text)!,
              requiredQty: parseNum(_qty.text)!,
              pricePerM3: parseNum(_price.text)!,
              method: _method,
              materialType: _material.text.trim(),
              mixName: mix?.s('name') ?? '',
              mix: mix == null ? const [] : partsOf(mix),
            );
      },
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DropdownButtonFormField<String>(
            initialValue: _customerId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'العميل'),
            items: [for (final c in customers) DropdownMenuItem(value: c.id, child: Text(c.s('name')))],
            onChanged: (v) => setState(() => _customerId = v),
            validator: (v) => v == null ? 'اختر العميل (أضفه من صفحة العملاء أولاً)' : null,
          ),
        ),
        appField(_site, 'الموقع'),
        appField(_strength, 'الجهد (كجم/سم²)', number: true),
        appField(_cement, 'المحتوى الأسمنتي', number: true),
        appField(_qty, 'الكمية المطلوبة (م³)', number: true),
        appField(_price, 'سعر المتر (ج.م)', number: true),
        appField(_material, 'نوع المادة'),
        DropdownButtonFormField<String>(
          initialValue: _method,
          decoration: const InputDecoration(labelText: 'طريقة الصب'),
          items: [for (final e in kPourMethods.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
          onChanged: (v) => setState(() => _method = v ?? _method),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String?>(
          initialValue: _mixId,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'الخلطة (لخصم الخامات من المخزن تلقائياً)'),
          items: [
            const DropdownMenuItem<String?>(value: null, child: Text('بدون خصم من المخزن')),
            for (final m in mixes) DropdownMenuItem<String?>(value: m.id, child: Text(m.s('name'))),
          ],
          onChanged: (v) => setState(() => _mixId = v),
        ),
        if (mix != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('لكل م³: ${partsOf(mix).map((p) => '${p.materialName} ${money(p.perM3)}').join(' • ')}',
                style: TextStyle(fontSize: 12, color: AppColors.muted)),
          ),
        const SizedBox(height: 12),
      ],
    );
  }
}

class _TicketForm extends ConsumerStatefulWidget {
  const _TicketForm();
  @override
  ConsumerState<_TicketForm> createState() => _TicketFormState();
}

class _TicketFormState extends ConsumerState<_TicketForm> {
  final _no = TextEditingController();
  final _driver = TextEditingController();
  final _truck = TextEditingController();
  final _qty = TextEditingController();
  String? _pourId;
  String? _method;

  @override
  void dispose() {
    for (final c in [_no, _driver, _truck, _qty]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final open = (ref.watch(poursProvider).valueOrNull ?? const <Pour>[]).where((p) => p.status != PourStatus.finished).toList();
    if (open.isEmpty) return const Padding(padding: EdgeInsets.all(24), child: Text('سجّل صبة جديدة أولاً (أو أعد فتح صبة منتهية).'));
    final existing = {for (final t in ref.watch(ticketsProvider).valueOrNull ?? const <Ticket>[]) t.ticketNo.trim().toUpperCase()};
    return SheetForm(
      title: 'بون جديد',
      button: 'حفظ البون',
      onSave: () => ref.read(operationsRepoProvider).addTicket(
            pour: open.firstWhere((p) => p.id == _pourId),
            ticketNo: _no.text.trim(),
            driverName: _driver.text.trim(),
            truckNo: _truck.text.trim(),
            qty: parseNum(_qty.text)!,
            method: _method,
          ),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DropdownButtonFormField<String>(
            initialValue: _pourId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'الصبة'),
            items: [for (final p in open) DropdownMenuItem(value: p.id, child: Text('${p.customerName} - ${p.site}', overflow: TextOverflow.ellipsis))],
            onChanged: (v) => setState(() {
              _pourId = v;
              _method = open.where((p) => p.id == v).firstOrNull?.method;
            }),
            validator: (v) => v == null ? 'اختر الصبة' : null,
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextFormField(
            controller: _no,
            decoration: const InputDecoration(labelText: 'رقم البون'),
            validator: (v) {
              final t = (v ?? '').trim();
              if (t.isEmpty) return 'مطلوب';
              if (existing.contains(t.toUpperCase())) return 'رقم البون ده مسجل قبل كده';
              return null;
            },
          ),
        ),
        appField(_driver, 'اسم السائق'),
        appField(_truck, 'رقم العربية (نفس كود المعدة)'),
        appField(_qty, 'الكمية (م³)', number: true),
        DropdownButtonFormField<String>(
          key: ValueKey(_pourId),
          initialValue: _method,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'طريقة الصب'),
          items: [for (final e in kPourMethods.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
          onChanged: (v) => _method = v,
          validator: (v) => v == null ? 'اختر طريقة الصب' : null,
        ),
        if (open.where((p) => p.id == _pourId).firstOrNull?.mix.isNotEmpty ?? false)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('الخامات هتتخصم من المخزن تلقائياً حسب خلطة الصبة',
                style: TextStyle(fontSize: 12, color: AppColors.muted)),
          ),
        const SizedBox(height: 12),
      ],
    );
  }
}

/// Correct a ticket: driver, truck, quantity, pour method (with a mandatory reason, kept in its history).
class TicketEditSheet extends ConsumerStatefulWidget {
  const TicketEditSheet(this.ticket, {super.key});
  final Ticket ticket;
  @override
  ConsumerState<TicketEditSheet> createState() => _TicketEditSheetState();
}

class _TicketEditSheetState extends ConsumerState<TicketEditSheet> {
  late final _driver = TextEditingController(text: widget.ticket.driverName);
  late final _truck = TextEditingController(text: widget.ticket.truckNo);
  late final _qty = TextEditingController(text: '${widget.ticket.qty}');
  final _reason = TextEditingController();
  late String _method = kPourMethods.containsKey(widget.ticket.method) ? widget.ticket.method : 'pump';

  @override
  void dispose() {
    for (final c in [_driver, _truck, _qty, _reason]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.ticket;
    final user = ref.watch(authStateProvider).valueOrNull;
    return SheetForm(
      title: 'تعديل بون ${t.ticketNo}',
      button: 'حفظ التعديل',
      onSave: () => ref.read(operationsRepoProvider).editTicket(
            t,
            driverName: _driver.text.trim(),
            truckNo: _truck.text.trim(),
            qty: parseNum(_qty.text)!,
            method: _method,
            reason: _reason.text.trim(),
            byName: (user?.displayName ?? '').trim().isNotEmpty ? user!.displayName!.trim() : (user?.email ?? ''),
          ),
      children: [
        Text(
            t.invoiceId.isNotEmpty
                ? 'البون عليه فاتورة: الكمية مش هتتعدل.'
                : 'لو غيّرت الكمية: إجمالي الصبة ومبيعات العميل والخامات المصروفة بيتعدلوا تلقائياً.',
            style: TextStyle(fontSize: 12, color: AppColors.muted)),
        const SizedBox(height: 12),
        appField(_driver, 'اسم السائق'),
        appField(_truck, 'رقم العربية'),
        appField(_qty, 'الكمية (م³)', number: true),
        DropdownButtonFormField<String>(
          initialValue: _method,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'طريقة الصب'),
          items: [for (final e in kPourMethods.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
          onChanged: (v) => setState(() => _method = v ?? _method),
        ),
        const SizedBox(height: 12),
        appField(_reason, 'سبب التعديل (إلزامي)', lines: 2),
      ],
    );
  }
}
