import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/roles.dart';
import '../../core/data/entity_repo.dart';
import '../../core/data/write_util.dart';
import '../../core/export/export_service.dart';
import '../../core/export/export_table.dart';
import '../../core/theme/app_colors.dart';
import '../../core/util/fmt.dart';
import '../../core/widgets/app_widgets.dart';
import '../auth/data/auth_repository.dart';
import '../notifications/notifications.dart';
import 'operations_repository.dart';

/// Work order: the station manager or the execution officer issues it, an operator accepts (or refuses)
/// before work starts; starting it opens the pour in production.
/// workOrders/{id}: {number, customer*, site, strength, cementContent, mix, qty, method, pricePerM3, scheduledAt, notes,
///                   status pending|accepted|rejected|inProgress|done|cancelled, createdBy*, acceptedBy*, responseNote, pourId}
const woStatusAr = {
  'pending': 'بانتظار موافقة التشغيل',
  'accepted': 'وافق التشغيل',
  'rejected': 'رفضه التشغيل',
  'inProgress': 'جاري التنفيذ',
  'done': 'تم التنفيذ',
  'cancelled': 'ملغى',
};

Color woColor(String s) => switch (s) {
      'accepted' => AppColors.info,
      'inProgress' => AppColors.accent,
      'done' => AppColors.success,
      'rejected' || 'cancelled' => AppColors.danger,
      _ => AppColors.warning,
    };

bool canIssueOrders(StationRole? r) => r != null && (r.isStationManager || r == StationRole.execution);
bool canAnswerOrders(StationRole? r) => r == StationRole.operations || (r?.isStationManager ?? false);

class WorkOrdersPage extends ConsumerStatefulWidget {
  const WorkOrdersPage({super.key});
  @override
  ConsumerState<WorkOrdersPage> createState() => _WorkOrdersPageState();
}

class _WorkOrdersPageState extends ConsumerState<WorkOrdersPage> {
  int _tab = 0;
  static const _tabs = [('المفتوحة', ['pending', 'accepted', 'inProgress']), ('المنتهية', ['done', 'rejected', 'cancelled'])];

  @override
  Widget build(BuildContext context) {
    final role = ref.watch(activeRoleProvider);
    final all = [...ref.watch(docsProvider('workOrders')).valueOrNull ?? const <Doc>[]]
      ..sort((a, b) => (b.d('scheduledAt') ?? DateTime(2000)).compareTo(a.d('scheduledAt') ?? DateTime(2000)));
    final list = all.where((o) => _tabs[_tab].$2.contains(o.s('status'))).toList();
    return NavyScaffold(
      title: 'أوامر التشغيل',
      actions: [
        ExportButton(
          category: 'التشغيل',
          table: () => ExportTable(
            title: 'أوامر التشغيل',
            company: ref.read(companyProvider)?.s('legalName') ?? '',
            columns: const [
              ExportColumn('الرقم'), ExportColumn('الموعد'), ExportColumn('العميل'), ExportColumn('الموقع'), ExportColumn('الجهد', numeric: true),
              ExportColumn('المحتوى'), ExportColumn('الكمية م³', numeric: true), ExportColumn('طريقة الصب'), ExportColumn('أصدره'), ExportColumn('التشغيل'), ExportColumn('الحالة'),
            ],
            rows: [
              for (final o in all)
                [
                  o.s('number'), o.d('scheduledAt'), o.s('customerName'), o.s('site'), o.n('strength'), o.s('mix'), o.n('qty'),
                  methodAr(o.s('method')), o.s('createdByName'), o.s('acceptedByName'), woStatusAr[o.s('status')] ?? '',
                ],
            ],
          ),
        ),
      ],
      fab: canIssueOrders(role)
          ? FloatingActionButton.extended(onPressed: () => context.push('/work-orders/new'), icon: const Icon(Icons.add_rounded), label: const Text('أمر تشغيل'))
          : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SegmentedButton<int>(
          segments: [for (var i = 0; i < _tabs.length; i++) ButtonSegment(value: i, label: Text(_tabs[i].$1))],
          selected: {_tab},
          onSelectionChanged: (s) => setState(() => _tab = s.first),
        ),
        const SizedBox(height: 12),
        if (list.isEmpty) const EmptyState(icon: Icons.engineering_outlined, text: 'لا توجد أوامر تشغيل هنا'),
        for (final o in list)
          Panel(
            padding: EdgeInsets.zero,
            accent: woColor(o.s('status')),
            child: ListTile(
              onTap: () => context.push('/work-orders/${o.id}'),
              title: Text('${o.s('customerName')} - ${o.s('site')}', style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(
                  '${dateStr(o.data['scheduledAt'])} ${timeStr(o.data['scheduledAt'])} - جهد ${money(o.n('strength'))} - ${money(o.n('qty'))} م³ - ${methodAr(o.s('method'))}',
                  style: TextStyle(fontSize: 12, color: AppColors.muted)),
              trailing: Pill(woStatusAr[o.s('status')] ?? '', woColor(o.s('status'))),
            ),
          ),
        const SizedBox(height: 80),
      ]),
    );
  }
}

class WorkOrderPage extends ConsumerStatefulWidget {
  const WorkOrderPage({super.key, this.id});
  final String? id;
  @override
  ConsumerState<WorkOrderPage> createState() => _WorkOrderPageState();
}

class _WorkOrderPageState extends ConsumerState<WorkOrderPage> {
  final _key = GlobalKey<FormState>();
  final _c = {for (final k in ['site', 'strength', 'cementContent', 'mix', 'qty', 'price', 'notes', 'customerName', 'customerPhone']) k: TextEditingController()};
  String? _customer;
  bool _manualCustomer = false; // a customer not (yet) registered in the customers list
  String _method = 'pump';
  DateTime _when = DateTime.now().add(const Duration(hours: 2));
  bool _busy = false;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  String get _me {
    final u = ref.read(authStateProvider).valueOrNull;
    return (u?.displayName?.trim().isNotEmpty ?? false) ? u!.displayName!.trim() : (u?.email ?? '');
  }

  Future<void> _issue(List<Doc> customers) async {
    if (!_key.currentState!.validate()) return;
    final repo = ref.read(entityRepoProvider);
    final cust = _manualCustomer ? null : customers.firstWhere((c) => c.id == _customer);
    final custName = cust?.s('name') ?? _c['customerName']!.text.trim();
    final number = repo.newNumber('WO');
    final id = await repo.save('workOrders', null, {
      'number': number,
      'customerId': cust?.id ?? '',
      'customerName': custName,
      'customerPhone': cust?.s('phone') ?? _c['customerPhone']!.text.trim(),
      'manualCustomer': _manualCustomer,
      'site': _c['site']!.text.trim(),
      'strength': parseNum(_c['strength']!.text) ?? 0,
      'cementContent': parseNum(_c['cementContent']!.text) ?? 0,
      'mix': _c['mix']!.text.trim(),
      'qty': parseNum(_c['qty']!.text) ?? 0,
      'pricePerM3': parseNum(_c['price']!.text) ?? 0,
      'method': _method,
      'scheduledAt': Timestamp.fromDate(_when),
      'notes': _c['notes']!.text.trim(),
      'status': 'pending',
      'createdByName': _me,
      'createdRole': ref.read(activeRoleProvider)?.name,
    });
    ref.read(notificationsRepoProvider).notify(
          NotifType.workOrder,
          'أمر تشغيل جديد $number',
          '$custName - ${_c['site']!.text.trim()} - ${dateStr(_when)} ${timeStr(_when)} - جهد ${_c['strength']!.text} - ${methodAr(_method)}',
          route: '/work-orders/$id',
          roles: ['operations'],
        );
    if (mounted) context.pushReplacement('/work-orders/$id');
  }

  Future<void> _answer(Doc o, String status, {String note = ''}) async {
    final repo = ref.read(entityRepoProvider);
    final patch = <String, Object?>{'status': status};
    if (status == 'accepted' || status == 'rejected') {
      patch.addAll({'acceptedBy': repo.uid, 'acceptedByName': _me, 'responseNote': note, 'answeredAt': FieldValue.serverTimestamp()});
    }
    if (status == 'inProgress') {
      // open the pour in production with the order's data
      await ref.read(operationsRepoProvider).addPour(
            customerId: o.s('customerId'),
            customerName: o.s('customerName'),
            site: o.s('site'),
            strength: o.n('strength'),
            cementContent: o.n('cementContent'),
            requiredQty: o.n('qty'),
            pricePerM3: o.n('pricePerM3'),
            method: o.s('method'),
            materialType: o.s('mix'),
          );
      patch['startedAt'] = FieldValue.serverTimestamp();
    }
    if (status == 'done') patch['doneAt'] = FieldValue.serverTimestamp();
    await softWait(repo.col('workOrders').doc(o.id).update(patch));
    if (status == 'accepted' || status == 'rejected') {
      ref.read(notificationsRepoProvider).notify(
            NotifType.workOrderDecision,
            status == 'accepted' ? 'التشغيل وافق على أمر ${o.s('number')}' : 'التشغيل رفض أمر ${o.s('number')}',
            '${o.s('customerName')} - ${o.s('site')}${note.isEmpty ? '' : ' - $note'}',
            route: '/work-orders/${o.id}',
            uid: o.s('createdBy'),
          );
    }
  }

  Future<void> _run(Future<void> Function() f, String ok) async {
    final m = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await f();
      m.showSnackBar(SnackBar(content: Text(ok)));
    } catch (e) {
      m.showSnackBar(SnackBar(content: Text('$e'), backgroundColor: AppColors.danger));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final role = ref.watch(activeRoleProvider);
    if (widget.id != null) return _view(role);
    final customers = ref.watch(docsProvider('customers')).valueOrNull ?? const <Doc>[];
    Widget f(String k, String label, {bool number = false, bool required = true}) => appField(_c[k]!, label, number: number, required: required);
    return NavyScaffold(
      title: 'أمر تشغيل جديد',
      bottom: PFilledButton(onPressed: _busy ? null : () => _run(() => _issue(customers), 'تم إرسال الأمر لعمال التشغيل'), child: const Text('إصدار الأمر')),
      child: Form(
        key: _key,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, icon: Icon(Icons.groups_rounded), label: Text('عميل مسجل')),
              ButtonSegment(value: true, icon: Icon(Icons.person_add_alt_rounded), label: Text('عميل جديد (يدوي)')),
            ],
            selected: {_manualCustomer},
            onSelectionChanged: (v) => setState(() => _manualCustomer = v.first),
          ),
          const SizedBox(height: 12),
          if (_manualCustomer) ...[
            f('customerName', 'اسم العميل'),
            f('customerPhone', 'رقم الموبايل', required: false),
          ] else
            DropdownButtonFormField<String>(
              initialValue: _customer,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'العميل', prefixIcon: Icon(Icons.groups_rounded)),
              items: [for (final c in customers) DropdownMenuItem(value: c.id, child: Text(c.s('name')))],
              onChanged: (v) => setState(() {
                _customer = v;
                final c = customers.firstWhere((x) => x.id == v);
                if (_c['site']!.text.isEmpty) _c['site']!.text = c.s('project');
              }),
              validator: (v) => v == null ? 'اختر العميل أو اكتبه يدوياً' : null,
            ),
          const SizedBox(height: 12),
          f('site', 'الموقع'),
          Row(children: [
            Expanded(child: f('strength', 'الجهد (كجم/سم²)', number: true)),
            const SizedBox(width: 10),
            Expanded(child: f('cementContent', 'محتوى الأسمنت (كجم/م³)', number: true)),
          ]),
          f('mix', 'المحتوى / نوع الخلطة', required: false),
          Row(children: [
            Expanded(child: f('qty', 'الكمية (م³)', number: true)),
            const SizedBox(width: 10),
            Expanded(child: f('price', 'سعر المتر (اختياري)', number: true, required: false)),
          ]),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: SegmentedButton<String>(
              segments: const [ButtonSegment(value: 'pump', label: Text('مضخة')), ButtonSegment(value: 'chute', label: Text('مزراب'))],
              selected: {_method},
              onSelectionChanged: (s) => setState(() => _method = s.first),
            ),
          ),
          DateField(label: 'تاريخ التنفيذ', initial: _when, onChanged: (d) => _when = DateTime(d.year, d.month, d.day, _when.hour, _when.minute)),
          OutlinedButton.icon(
            onPressed: () async {
              final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_when));
              if (t != null) setState(() => _when = DateTime(_when.year, _when.month, _when.day, t.hour, t.minute));
            },
            icon: const Icon(Icons.schedule_rounded),
            label: Text('الساعة ${timeStr(_when)}'),
          ),
          const SizedBox(height: 12),
          f('notes', 'تعليمات للتشغيل', required: false),
          if (!canIssueOrders(role)) const Text('إصدار الأوامر لمدير المحطة ومسؤول التنفيذ فقط', style: TextStyle(color: AppColors.danger)),
        ]),
      ),
    );
  }

  Widget _view(StationRole? role) {
    final o = ref.watch(docProvider(('workOrders', widget.id!))).valueOrNull;
    if (o == null) return const NavyScaffold(title: 'أمر تشغيل', child: Center(child: CircularProgressIndicator()));
    final st = o.s('status');
    final me = ref.watch(authStateProvider).valueOrNull?.uid;
    Widget row(String k, String v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 120, child: Text(k, style: TextStyle(color: AppColors.muted))),
            Expanded(child: Text(v, style: const TextStyle(fontWeight: FontWeight.w700))),
          ]),
        );
    Widget? bottom;
    if (st == 'pending' && canAnswerOrders(role)) {
      bottom = Row(children: [
        Expanded(flex: 2, child: PFilledButton(onPressed: _busy ? null : () => _run(() => _answer(o, 'accepted'), 'تمت الموافقة'), child: const Text('موافقة على الأمر'))),
        const SizedBox(width: 10),
        Expanded(
          child: POutlinedButton(
            onPressed: _busy
                ? null
                : () async {
                    final c = TextEditingController();
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (_) => AlertDialog(
                        title: const Text('رفض أمر التشغيل'),
                        content: TextField(controller: c, decoration: const InputDecoration(labelText: 'السبب (مثال: المضخة في الصيانة)')),
                        actions: [FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('رفض'))],
                      ),
                    );
                    if (ok == true) await _run(() => _answer(o, 'rejected', note: c.text.trim()), 'تم الرفض');
                  },
            child: const Text('رفض'),
          ),
        ),
      ]);
    } else if (st == 'accepted' && (canAnswerOrders(role) || canIssueOrders(role))) {
      bottom = PFilledButton(onPressed: _busy ? null : () => _run(() => _answer(o, 'inProgress'), 'بدأ التنفيذ وتم فتح الصبة في الإنتاج'), child: const Text('بدء التنفيذ'));
    } else if (st == 'inProgress') {
      bottom = PFilledButton(onPressed: _busy ? null : () => _run(() => _answer(o, 'done'), 'تم إنهاء الأمر'), child: const Text('تم التنفيذ'));
    } else if (st == 'pending' && o.s('createdBy') == me) {
      bottom = POutlinedButton(onPressed: _busy ? null : () => _run(() => _answer(o, 'cancelled'), 'تم الإلغاء'), child: const Text('إلغاء الأمر'));
    }
    return NavyScaffold(
      title: 'أمر تشغيل ${o.s('number')}',
      bottom: bottom,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Panel(accent: woColor(st), child: Text(woStatusAr[st] ?? st, style: TextStyle(fontWeight: FontWeight.w800, color: woColor(st)))),
        Panel(
          child: Column(children: [
            row('العميل', '${o.s('customerName')}${o.data['manualCustomer'] == true ? ' (غير مسجل)' : ''}${o.s('customerPhone').isEmpty ? '' : ' - ${o.s('customerPhone')}'}'),
            row('الموقع', o.s('site')),
            row('الموعد', '${dateStr(o.data['scheduledAt'])} الساعة ${timeStr(o.data['scheduledAt'])}'),
            row('الجهد', '${money(o.n('strength'))} كجم/سم²'),
            if (o.n('cementContent') > 0) row('محتوى الأسمنت', '${money(o.n('cementContent'))} كجم/م³'),
            if (o.s('mix').isNotEmpty) row('المحتوى / الخلطة', o.s('mix')),
            row('الكمية', '${money(o.n('qty'))} م³'),
            row('طريقة الصب', methodAr(o.s('method'))),
            if (o.s('notes').isNotEmpty) row('تعليمات', o.s('notes')),
            const Divider(),
            row('أصدره', o.s('createdByName')),
            if (o.s('acceptedByName').isNotEmpty) row(st == 'rejected' ? 'رفضه' : 'وافق عليه', o.s('acceptedByName')),
            if (o.s('responseNote').isNotEmpty) row('ملاحظة التشغيل', o.s('responseNote')),
          ]),
        ),
      ]),
    );
  }
}
