import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/entity_repo.dart';
import '../data/write_util.dart';
import 'branded_pdf.dart';

/// Images live in their own small documents (settings/brand_{kind}) so they sync offline
/// and stay well under the Firestore 1 MB document limit.
const kBrandImages = {'logo': 'الشعار', 'companyStamp': 'الختم الإلكتروني للشركة', 'labStamp': 'ختم المعمل'};
const kMaxImageBytes = 250 * 1024;

Uint8List? _img(Doc? d) {
  final s = d?.s('data') ?? '';
  if (s.isEmpty) return null;
  try {
    return base64Decode(s);
  } catch (_) {
    return null;
  }
}

final brandImageProvider = Provider.family<Uint8List?, String>((ref, kind) => _img(ref.watch(docProvider(('settings', 'brand_$kind'))).valueOrNull));

/// Everything printed on letterheads, built from settings/company and the brand images.
final brandingProvider = Provider<Branding>((ref) {
  final c = ref.watch(companyProvider);
  return Branding(
    name: c?.s('legalName') ?? '',
    nameEn: c?.s('nameEn') ?? '',
    tagline: (c?.s('tagline').isNotEmpty ?? false) ? c!.s('tagline') : 'FOR READY-MIX CONCRETE',
    address: c?.s('addressLines') ?? '',
    phones: c?.s('phone') ?? '',
    email: c?.s('email') ?? '',
    companyStampText: c?.s('companyStampText') ?? '',
    labStampText: c?.s('labStampText') ?? '',
    logo: ref.watch(brandImageProvider('logo')),
    companyStamp: ref.watch(brandImageProvider('companyStamp')),
    labStamp: ref.watch(brandImageProvider('labStamp')),
  );
});

/// Picks a PNG / JPG and saves it. Returns an Arabic error, or null on success / cancel.
Future<String?> pickBrandImage(EntityRepo repo, String kind) async {
  final picked = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['png', 'jpg', 'jpeg']);
  final f = picked.firstOrNull;
  if (f == null) return null;
  final bytes = await f.readAsBytes();
  if (bytes.length > kMaxImageBytes) {
    return 'الصورة أكبر من ${kMaxImageBytes ~/ 1024} كيلوبايت. استخدم صورة PNG أصغر (يفضل خلفية شفافة وعرض 600 بكسل).';
  }
  await softWait(repo.col('settings').doc('brand_$kind').set({'data': base64Encode(bytes), 'name': f.name, 'updatedBy': repo.uid}));
  return null;
}

Future<void> removeBrandImage(EntityRepo repo, String kind) => softWait(repo.col('settings').doc('brand_$kind').set({'data': '', 'updatedBy': repo.uid}));
