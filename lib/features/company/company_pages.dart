import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/archive/blob_store.dart';
import '../../core/data/entity_repo.dart';
import '../../core/data/write_util.dart';
import '../../core/export/branding_provider.dart';
import '../auth/data/auth_repository.dart';
import '../einvoice/data/invoice_repo.dart';
import 'independent_branches.dart';
import '../../core/license/license.dart';
import '../../core/theme/app_colors.dart';
import '../../core/util/fmt.dart';
import '../../core/widgets/app_widgets.dart';

/// settings/company: legal identity, address, tax registration and e-invoice integration.
class CompanyPage extends ConsumerStatefulWidget {
  const CompanyPage({super.key});
  @override
  ConsumerState<CompanyPage> createState() => _CompanyPageState();
}

class _CompanyPageState extends ConsumerState<CompanyPage> {
  static const _fields = <(String, String, bool)>[
    // key, label, ltr
    ('legalName', 'الاسم القانوني للشركة (كما في البطاقة الضريبية)', false),
    ('taxId', 'رقم التسجيل الضريبي (9 أرقام)', true),
    ('commercialRegister', 'رقم السجل التجاري', true),
    ('activityCode', 'كود النشاط لدى المصلحة (4 أرقام، مثال 2395)', true),
    ('governate', 'المحافظة', false),
    ('regionCity', 'المدينة / المنطقة', false),
    ('street', 'الشارع', false),
    ('buildingNumber', 'رقم المبنى', true),
    ('etaBranchId', 'كود الفرع لدى المصلحة (0 للمركز الرئيسي)', true),
    ('phone', 'الهاتف', true),
    ('email', 'البريد الإلكتروني', true),
    ('invoicePrefix', 'بادئة أرقام الفواتير (مثال INV)', true),
    ('defaultItemCode', 'كود الصنف الافتراضي للخرسانة (EGS)', true),
    ('etaGatewayUrl', 'رابط بوابة التوقيع والإرسال (https://...)', true),
    // letterhead & stamps (index 14..)
    ('nameEn', 'اسم الشركة بالإنجليزية (يظهر في الترويسة إن لم يوجد شعار)', true),
    ('tagline', 'الشعار النصي تحت الاسم (مثال FOR READY-MIX CONCRETE)', true),
    ('addressLines', 'العنوان في الترويسة (كل سطر في سطر)', false),
    ('companyStampText', 'نص الختم الإلكتروني للشركة (إن لم ترفع صورة الختم)', false),
    ('labStampText', 'نص ختم المعمل (إن لم ترفع صورة الختم)', false),
    ('gmName', 'اسم المدير العام (يوقّع عروض الأسعار)', false),
    ('qcManagerName', 'اسم مدير الجودة / المعمل (يوقّع تقارير التكسير)', false),
  ];
  final _c = {for (final f in _fields) f.$1: TextEditingController()};
  double _vat = 14;
  String _env = 'preprod';
  bool _loaded = false, _busy = false;
  final _key = GlobalKey<FormState>();

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _load(Doc? d) {
    if (_loaded || d == null) return;
    _loaded = true;
    for (final f in _fields) {
      _c[f.$1]!.text = d.s(f.$1);
    }
    if (d.data['defaultVat'] is num) _vat = (d.data['defaultVat'] as num).toDouble();
    if (d.s('etaEnvironment').isNotEmpty) _env = d.s('etaEnvironment');
  }

  Future<void> _save() async {
    if (!_key.currentState!.validate()) return;
    setState(() => _busy = true);
    final m = ScaffoldMessenger.of(context);
    try {
      final repo = ref.read(entityRepoProvider);
      await softWait(repo.col('settings').doc('company').set({
        for (final f in _fields) f.$1: _c[f.$1]!.text.trim(),
        'defaultVat': _vat,
        'etaEnvironment': _env,
        'updatedAt': FieldValue.serverTimestamp(),
        'updatedBy': repo.uid,
      }, SetOptions(merge: true)));
      m.showSnackBar(const SnackBar(content: Text('تم حفظ بيانات الشركة')));
    } catch (e) {
      m.showSnackBar(SnackBar(content: Text('تعذر الحفظ: $e'), backgroundColor: AppColors.danger));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _testGateway(BuildContext context) async {
    final url = _c['etaGatewayUrl']!.text.trim();
    if (url.isEmpty) return;
    String title, body;
    try {
      final h = await InvoiceRepo.gatewayHealth(url);
      final cert = (h['certificate'] as Map?) ?? const {};
      final tenant = ref.read(selectedTenantProvider)?.tenantId ?? '';
      final tenants = (h['tenants'] as List? ?? const []).map((e) => '$e').toList();
      final envOk = h['environment'] == _env;
      title = h['ok'] == true && envOk && tenants.contains(tenant) ? 'البوابة تعمل' : 'البوابة تعمل لكن تحتاج ضبط';
      body = [
        'الشهادة: ${'${cert['subject'] ?? ''}'.replaceAll('\n', '، ')}',
        'صالحة حتى: ${cert['validTo'] ?? '-'}${cert['expired'] == true ? ' (منتهية!)' : ''}',
        'نوع التوقيع: ${h['signer'] == 'pkcs11' ? 'توكن USB' : 'ملف مفتاح (للتجربة)'}',
        'البيئة: ${h['environment'] == 'prod' ? 'الإنتاج' : 'التجريبية'}${envOk ? '' : ' - لا تطابق الإعداد هنا!'}',
        if (!tenants.contains(tenant)) 'كود هذه الشركة ($tenant) غير مضاف في ALLOWED_TENANTS بالبوابة',
      ].join('\n');
    } catch (e) {
      title = 'تعذر الوصول للبوابة';
      body = '$e\nتأكد أن البوابة تعمل وأن الرابط يبدأ بـ https:// ويمكن فتحه من الإنترنت.';
    }
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('حسناً'))],
      ),
    );
  }

  String? _check(String key, String? v) {
    final t = (v ?? '').trim();
    if (key == 'legalName' && t.isEmpty) return 'مطلوب';
    if (key == 'taxId' && t.isNotEmpty && !RegExp(r'^\d{9}$').hasMatch(t)) return '9 أرقام';
    if (key == 'activityCode' && t.isNotEmpty && !RegExp(r'^\d{4}$').hasMatch(t)) return '4 أرقام';
    if (key == 'etaGatewayUrl' && t.isNotEmpty && !t.startsWith('https://')) return 'يجب أن يبدأ بـ https://';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final company = ref.watch(companyProvider);
    _load(company);
    final lic = ref.watch(licenseProvider);
    Widget field((String, String, bool) f) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextFormField(
            controller: _c[f.$1],
            textDirection: f.$3 ? TextDirection.ltr : null,
            maxLines: f.$1 == 'addressLines' ? 3 : 1,
            decoration: InputDecoration(labelText: f.$2),
            validator: (v) => _check(f.$1, v),
          ),
        );
    return NavyScaffold(
      title: 'بيانات الشركة والضرائب',
      bottom: PFilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'جاري الحفظ...' : 'حفظ')),
      child: Form(
        key: _key,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SectionTitle('الهوية القانونية'),
          Panel(child: Column(children: [for (final f in _fields.take(4)) field(f)])),
          const SectionTitle('العنوان (مطلوب في الفاتورة الإلكترونية)'),
          Panel(child: Column(children: [for (final f in _fields.skip(4).take(7)) field(f)])),
          const SectionTitle('الفوترة والضرائب'),
          Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              field(_fields[11]),
              field(_fields[12]),
              Text('نسبة ضريبة القيمة المضافة الافتراضية', style: TextStyle(color: AppColors.muted)),
              const SizedBox(height: 6),
              SegmentedButton<double>(
                segments: const [ButtonSegment(value: 14, label: Text('14%')), ButtonSegment(value: 5, label: Text('5%')), ButtonSegment(value: 0, label: Text('معفى'))],
                selected: {_vat},
                onSelectionChanged: (s) => setState(() => _vat = s.first),
              ),
            ]),
          ),
          const SectionTitle('الترويسة والأختام الإلكترونية'),
          Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final f in _fields.skip(14)) field(f),
              for (final k in kBrandImages.keys) _BrandImageTile(k),
              Text('تظهر الصور في عروض الأسعار وتقارير التكسير والفواتير. استخدم PNG بخلفية شفافة (أقل من 250 كيلوبايت). '
                  'بدون صورة يُرسم ختم بالنص المكتوب أعلاه.', style: TextStyle(fontSize: 12, color: AppColors.muted, height: 1.6)),
            ]),
          ),
          if (lic.has('einvoice')) ...[
            const SectionTitle('الربط مع منظومة الفاتورة الإلكترونية (ETA)'),
            Panel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SegmentedButton<String>(
                  segments: const [ButtonSegment(value: 'preprod', label: Text('بيئة تجريبية')), ButtonSegment(value: 'prod', label: Text('بيئة الإنتاج'))],
                  selected: {_env},
                  onSelectionChanged: (s) => setState(() => _env = s.first),
                ),
                const SizedBox(height: 12),
                field(_fields[13]),
                Text(
                  'تتطلب المنظومة توقيع كل مستند بشهادة التوقيع الإلكتروني (USB Token / HSM) الخاصة بالشركة، لذلك يرسل التطبيق المستند '
                  'إلى بوابة توقيع خاصة بالشركة (خدمة سحابية أو جهاز عليه التوكن) تقوم بالتوقيع والإرسال وتعيد رقم المستند (UUID). '
                  'بدون بوابة: صدّر ملف JSON من الفاتورة ووقّعه بأداة المصلحة.',
                  style: TextStyle(fontSize: 12, color: AppColors.muted, height: 1.6),
                ),
                OutlinedButton.icon(
                  onPressed: () => _testGateway(context),
                  icon: const Icon(Icons.wifi_tethering_rounded, size: 18),
                  label: const Text('اختبار الاتصال بالبوابة'),
                ),
                TextButton.icon(
                  onPressed: () => launchUrl(Uri.parse('https://sdk.invoicing.eta.gov.eg/')),
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: const Text('دليل المطورين للمنظومة (SDK)'),
                ),
              ]),
            ),
          ],
        ]),
      ),
    );
  }
}

/// Branches of the company (multi-branch plans).
/// Branches = independent stations: each one has its own treasury, customers, stock, staff and users.
class BranchesPage extends ConsumerWidget {
  const BranchesPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return const NavyScaffold(
      title: 'الفروع',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        IndependentBranchesPanel(usedBranches: 0),
      ]),
    );
  }
}

/// Files saved to the company's cloud archive (Firebase Storage).
class DocumentsPage extends ConsumerStatefulWidget {
  const DocumentsPage({super.key});
  @override
  ConsumerState<DocumentsPage> createState() => _DocumentsPageState();
}

class _DocumentsPageState extends ConsumerState<DocumentsPage> {
  String? _cat;
  String? _opening;

  Future<void> _open(Doc d) async {
    final messenger = ScaffoldMessenger.of(context);
    if (d.s('url').isNotEmpty) {
      await launchUrl(Uri.parse(d.s('url')), mode: LaunchMode.externalApplication);
      return;
    }
    setState(() => _opening = d.id);
    try {
      final chunks = d.n('chunks').toInt();
      if (chunks <= 0) throw 'هذا الملف اتحفظ قبل تفعيل الأرشيف المجاني ومحتواه مش موجود';
      final bytes = await BlobStore(ref.read(entityRepoProvider).tenantId, 'documentBlobs').get(d.id, chunks);
      final where = await openBytes(d.s('name'), bytes, d.s('mime'));
      if (where != null) messenger.showSnackBar(SnackBar(content: Text('اتحفظ في: $where')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('تعذر فتح الملف: $e'), backgroundColor: AppColors.danger));
    } finally {
      if (mounted) setState(() => _opening = null);
    }
  }
  @override
  Widget build(BuildContext context) {
    final docs = ref.watch(docsProvider('documents')).valueOrNull ?? const <Doc>[];
    final cats = {for (final d in docs) d.s('category')}.where((c) => c.isNotEmpty).toList()..sort();
    final list = docs.where((d) => _cat == null || d.s('category') == _cat).toList();
    return NavyScaffold(
      title: 'أرشيف المستندات السحابي',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (cats.isNotEmpty)
          Wrap(spacing: 8, runSpacing: 8, children: [
            ChoiceChip(label: const Text('الكل'), selected: _cat == null, onSelected: (_) => setState(() => _cat = null)),
            for (final c in cats) ChoiceChip(label: Text(c), selected: _cat == c, onSelected: (_) => setState(() => _cat = c)),
          ]),
        const SizedBox(height: 10),
        if (list.isEmpty)
          const EmptyState(icon: Icons.cloud_outlined, text: 'لا توجد ملفات بعد.\nمن أي شاشة: زر التصدير ← حفظ في سحابة الشركة.'),
        for (final d in list)
          Panel(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: IconBox(
                  d.s('mime').contains('pdf') ? Icons.picture_as_pdf_rounded : (d.s('mime').contains('sheet') ? Icons.table_chart_rounded : Icons.description_rounded),
                  d.s('mime').contains('pdf') ? AppColors.danger : AppColors.success),
              title: Text(d.s('name'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('${d.s('category')} - ${dateStr(d.data['createdAt'])} - ${(d.n('size') / 1024).toStringAsFixed(0)} KB',
                  style: TextStyle(fontSize: 12, color: AppColors.muted)),
              trailing: _opening == d.id
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                  : const Icon(Icons.open_in_new_rounded),
              onTap: _opening != null ? null : () => _open(d),
            ),
          ),
      ]),
    );
  }
}

class _BrandImageTile extends ConsumerWidget {
  const _BrandImageTile(this.kind);
  final String kind;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final img = ref.watch(brandImageProvider(kind));
    final repo = ref.read(entityRepoProvider);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(children: [
        Container(
          width: 84,
          height: 56,
          decoration: BoxDecoration(color: Colors.white, border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(8)),
          child: img == null ? Icon(Icons.image_outlined, color: AppColors.faint) : Image.memory(img, fit: BoxFit.contain),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(kBrandImages[kind]!, style: const TextStyle(fontWeight: FontWeight.w700))),
        TextButton(
          onPressed: () async {
            final err = await pickBrandImage(repo, kind);
            if (err != null && context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err), backgroundColor: AppColors.danger));
            }
          },
          child: Text(img == null ? 'رفع' : 'تغيير'),
        ),
        if (img != null) IconButton(onPressed: () => removeBrandImage(repo, kind), icon: const Icon(Icons.delete_outline_rounded, color: AppColors.danger)),
      ]),
    );
  }
}
