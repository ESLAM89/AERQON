import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/defs.dart';
import '../../core/data/entity_page.dart';
import '../../core/data/entity_repo.dart';
import '../../core/license/license.dart';
import '../../core/util/fmt.dart';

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

class ExpensesPage extends StatelessWidget {
  const ExpensesPage({super.key});
  @override
  Widget build(BuildContext context) => EntityPage(expenseDef);
}

class ChequesPage extends ConsumerWidget {
  const ChequesPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => EntityPage(
        chequeDef,
        tabs: [
          ('الكل', (_) => true),
          ('معلّقة', (d) => d.s('status') == 'pending'),
          ('محصّلة', (d) => d.s('status') == 'collected'),
          ('مرتجعة', (d) => d.s('status') == 'returned'),
        ],
        onTap: (d) async {
          if (d.s('status') != 'pending') return;
          final s = await _pickStatus(context, 'شيك ${d.s('number')}', {
            'collected': 'تم التحصيل / الصرف (يُسجَّل في الخزينة)',
            'returned': 'مرتجع',
          }, d.s('status'));
          if (s == null || !context.mounted) return;
          final repo = ref.read(entityRepoProvider);
          if (s == 'returned') {
            await repo.update('cheques', d.id, {'status': 'returned'});
            return;
          }
          // collected: choose where the money lands (cash treasury or a bank account)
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
          await repo.settleCheque(d, bankAccount: bank);
        },
      );
}

class QuotationsPage extends ConsumerWidget {
  const QuotationsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => EntityPage(
        quotationDef,
        onTap: (d) async {
          final s = await _pickStatus(context, 'عرض ${d.s('customerName')} - ${money(d.n('qty') * d.n('unitPrice'))} ج.م', quoteStatusAr, d.s('status'));
          if (s != null) await ref.read(entityRepoProvider).update('quotations', d.id, {'status': s});
        },
      );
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
