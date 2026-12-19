import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/defs.dart';
import '../../core/data/entity_page.dart';
import '../../core/attachments/attachments.dart';
import '../audit/change_requests.dart';
import '../../core/data/entity_repo.dart';
import '../../core/theme/app_colors.dart';
import '../../core/util/fmt.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/license/license.dart';

/// Shows a dialog with one button per status and returns the chosen status key.
Future<String?> _pickStatus(BuildContext context, String title, Map<String, String> options, String current) =>
    showDialog<String>(
      context: context,
      builder: (_) => SimpleDialog(
        title: Text(title),
        children: [
          for (final e in options.entries)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, e.key),
              child: Row(children: [
                Icon(e.key == current ? Icons.radio_button_checked : Icons.radio_button_off, size: 20),
                const SizedBox(width: 10),
                Text(e.value),
              ]),
            ),
        ],
      ),
    );

class ExpensesPage extends ConsumerWidget {
  const ExpensesPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => EntityPage(expenseDef, onEdit: (d) => requestEdit(context, ref, 'expenses', d), onDelete: (d) => requestVoid(context, ref, 'expenses', d));
}

class ChequesPage extends ConsumerWidget {
  const ChequesPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => EntityPage(
        chequeDef,
        onEdit: (d) => requestEdit(context, ref, 'cheques', d),
        onDelete: (d) => requestVoid(context, ref, 'cheques', d),
        tabs: [
          ('الكل', (_) => true),
          ('معلّقة', (d) => d.s('status') == 'pending'),
          ('محصّلة', (d) => d.s('status') == 'collected'),
          ('مرتجعة', (d) => d.s('status') == 'returned'),
        ],
        onTap: (d) => showSheet(context, ChequeSheet(d.id)),
      );
}

/// Cheque details: notes, photos of the cheque, and collect / return actions.
class ChequeSheet extends ConsumerStatefulWidget {
  const ChequeSheet(this.id, {super.key});
  final String id;
  @override
  ConsumerState<ChequeSheet> createState() => _ChequeSheetState();
}

class _ChequeSheetState extends ConsumerState<ChequeSheet> {
  TextEditingController? _notes;
  bool _busy = false;

  @override
  void dispose() {
    _notes?.dispose();
    super.dispose();
  }

  Future<void> _settle(Doc d) async {
    final repo = ref.read(entityRepoProvider);
    final banks = ref.read(licenseProvider).has('banking') ? (ref.read(docsProvider('bankAccounts')).valueOrNull ?? const <Doc>[]) : const <Doc>[];
    Doc? bank;
    if (banks.isNotEmpty) {
      final pick = await showDialog<String>(
        context: context,
        builder: (_) => SimpleDialog(
          title: Text(d.s('kind') == 'in' ? 'إيداع الشيك في' : 'صرف الشيك من'),
          children: [
            SimpleDialogOption(onPressed: () => Navigator.pop(context, ''), child: const Text('الخزينة النقدية')),
            for (final b in banks) SimpleDialogOption(onPressed: () => Navigator.pop(context, b.id), child: Text('${b.s('name')} - ${b.s('bank')}')),
          ],
        ),
      );
      if (pick == null) return;
      bank = banks.where((b) => b.id == pick).firstOrNull;
    }
    setState(() => _busy = true);
    await repo.settleCheque(d, bankAccount: bank);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(docProvider(('cheques', widget.id))).valueOrNull;
    if (d == null) return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
    _notes ??= TextEditingController(text: d.s('notes'));
    final pending = d.s('status') == 'pending';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('شيك ${d.s('kind') == 'in' ? 'وارد' : 'صادر'} رقم ${d.s('number')}', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.ink)),
      const SizedBox(height: 4),
      Text('${d.s('party')} - ${d.s('bank')} - استحقاق ${dateStr(d.data['dueDate'])}', style: TextStyle(color: AppColors.muted)),
      Text('${money(d.n('amount'))} ج.م - ${chequeStatusAr[d.s('status')] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
      const SizedBox(height: 12),
      TextField(controller: _notes, maxLines: 3, decoration: const InputDecoration(labelText: 'ملاحظات')),
      Align(
        alignment: AlignmentDirectional.centerEnd,
        child: TextButton(
          onPressed: () async {
            await ref.read(entityRepoProvider).update('cheques', d.id, {'notes': _notes!.text.trim()});
            if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ الملاحظات')));
          },
          child: const Text('حفظ الملاحظات'),
        ),
      ),
      AttachmentsPanel(collection: 'cheques', docId: d.id, title: 'صور الشيك'),
      const SizedBox(height: 16),
      if (pending)
        Row(children: [
          Expanded(child: PFilledButton(onPressed: _busy ? null : () => _settle(d), child: Text(d.s('kind') == 'in' ? 'تم التحصيل' : 'تم الصرف'))),
          const SizedBox(width: 10),
          Expanded(
            child: POutlinedButton(
              onPressed: _busy
                  ? null
                  : () async {
                      await ref.read(entityRepoProvider).update('cheques', d.id, {'status': 'returned', 'notes': _notes!.text.trim()});
                      if (context.mounted) Navigator.pop(context);
                    },
              child: const Text('مرتجع'),
            ),
          ),
        ]),
    ]);
  }
}

class PumpsPage extends ConsumerWidget {
  const PumpsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => EntityPage(
        pumpBookingDef,
        onTap: (d) async {
          final s = await _pickStatus(context, 'حجز ${d.s('customerName')}', pumpStatusAr, d.s('status'));
          if (s != null) await ref.read(entityRepoProvider).update('pumpBookings', d.id, {'status': s});
        },
      );
}

class LabPage extends StatelessWidget {
  const LabPage({super.key});
  @override
  Widget build(BuildContext context) => EntityPage(concreteTestDef);
}

class MixesPage extends StatelessWidget {
  const MixesPage({super.key});
  @override
  Widget build(BuildContext context) => EntityPage(mixDesignDef);
}

/// Owner-level approval flow for recommendations: pending -> approved/rejected -> executed.
Future<void> reviewRecommendation(BuildContext context, WidgetRef ref, Doc d) async {
  final s = await _pickStatus(context, d.s('title'), recStatusAr, d.s('status'));
  if (s == null) return;
  await ref.read(entityRepoProvider).update('recommendations', d.id, {
    'status': s,
    'reviewedAt': DateTime.now(),
    'reviewedBy': ref.read(entityRepoProvider).uid,
  });
}

class RecommendationsPage extends ConsumerWidget {
  const RecommendationsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => EntityPage(
        recommendationDef,
        tabs: [
          ('الكل', (_) => true),
          ('بانتظار الاعتماد', (d) => d.s('status') == 'pending'),
          ('معتمدة', (d) => d.s('status') == 'approved' || d.s('status') == 'executed'),
        ],
        onTap: (d) => reviewRecommendation(context, ref, d),
      );
}
