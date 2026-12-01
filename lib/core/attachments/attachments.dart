import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../data/entity_repo.dart';
import '../data/write_util.dart';
import '../theme/app_colors.dart';
import '../util/fmt.dart';

/// Photos (cheques, supply tickets, receipts) stored as compressed JPEG in `attachments/{id}`.
/// Kept in Firestore (not Storage) so it works offline and without a paid Firebase plan.
const kMaxAttachmentBytes = 600 * 1024;

/// Downscales to at most [maxSide] px and re-encodes as JPEG until it fits [kMaxAttachmentBytes].
Uint8List compressImage(Uint8List bytes, {int maxSide = 1400}) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw 'صيغة الصورة غير مدعومة';
  var image = decoded;
  var side = maxSide;
  var quality = 72;
  for (;;) {
    if (image.width > side || image.height > side) {
      image = image.width >= image.height ? img.copyResize(decoded, width: side) : img.copyResize(decoded, height: side);
    }
    final out = Uint8List.fromList(img.encodeJpg(image, quality: quality));
    if (out.length <= kMaxAttachmentBytes || side < 500) return out;
    side = (side * .75).round();
    quality = (quality - 8).clamp(40, 90);
  }
}

class AttachmentsRepo {
  AttachmentsRepo(this.base);
  final EntityRepo base;

  Future<void> add(String parentCollection, String parentId, Uint8List raw, {String note = '', String kind = 'photo'}) async {
    final jpeg = await compute(compressImage, raw);
    await softWait(base.col('attachments').doc().set({
      'parentCollection': parentCollection,
      'parentId': parentId,
      'kind': kind,
      'mime': 'image/jpeg',
      'data': base64Encode(jpeg),
      'size': jpeg.length,
      'note': note,
      'createdAt': FieldValue.serverTimestamp(),
      'createdBy': base.uid,
    }));
  }

  Future<void> setNote(String id, String note) => base.update('attachments', id, {'note': note});
}

final attachmentsRepoProvider = Provider<AttachmentsRepo>((ref) => AttachmentsRepo(ref.watch(entityRepoProvider)));

/// Attachments of one document: (collection, id).
final attachmentsOfProvider = Provider.family<List<Doc>, (String, String)>((ref, p) {
  final all = ref.watch(docsWhereProvider(('attachments', 'parentId', p.$2))).valueOrNull ?? const <Doc>[];
  return all.where((d) => d.s('parentCollection') == p.$1).toList();
});

/// Camera or gallery; returns the raw bytes or null when cancelled.
Future<Uint8List?> pickPhoto(BuildContext context) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    builder: (_) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(leading: const Icon(Icons.photo_camera_rounded), title: const Text('تصوير بالكاميرا'), onTap: () => Navigator.pop(context, ImageSource.camera)),
        ListTile(leading: const Icon(Icons.photo_library_rounded), title: const Text('اختيار من المعرض'), onTap: () => Navigator.pop(context, ImageSource.gallery)),
      ]),
    ),
  );
  if (source == null) return null;
  final x = await ImagePicker().pickImage(source: source, maxWidth: 2000, imageQuality: 85);
  return x?.readAsBytes();
}

Uint8List? attachmentBytes(Doc d) {
  try {
    return base64Decode(d.s('data'));
  } catch (_) {
    return null;
  }
}

/// Thumbnails + "add photo" + editable note for each photo.
class AttachmentsPanel extends ConsumerStatefulWidget {
  const AttachmentsPanel({super.key, required this.collection, required this.docId, this.title = 'الصور والمرفقات', this.canAdd = true});
  final String collection, docId, title;
  final bool canAdd;
  @override
  ConsumerState<AttachmentsPanel> createState() => _AttachmentsPanelState();
}

class _AttachmentsPanelState extends ConsumerState<AttachmentsPanel> {
  bool _busy = false;

  Future<void> _add() async {
    final m = ScaffoldMessenger.of(context);
    final bytes = await pickPhoto(context);
    if (bytes == null) return;
    setState(() => _busy = true);
    try {
      await ref.read(attachmentsRepoProvider).add(widget.collection, widget.docId, bytes);
    } catch (e) {
      m.showSnackBar(SnackBar(content: Text('تعذر حفظ الصورة: $e'), backgroundColor: AppColors.danger));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(attachmentsOfProvider((widget.collection, widget.docId)));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: Text('${widget.title} (${list.length})', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.ink))),
        if (widget.canAdd)
          TextButton.icon(
            onPressed: _busy ? null : _add,
            icon: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.add_a_photo_rounded, size: 18),
            label: const Text('إضافة صورة'),
          ),
      ]),
      if (list.isEmpty) Text('لا توجد صور بعد', style: TextStyle(color: AppColors.muted, fontSize: 12)),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final a in list)
          GestureDetector(
            onTap: () => _open(context, a),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Container(
                width: 86,
                height: 86,
                color: AppColors.surfaceAlt,
                child: attachmentBytes(a) == null ? const Icon(Icons.broken_image_outlined) : Image.memory(attachmentBytes(a)!, fit: BoxFit.cover),
              ),
            ),
          ),
      ]),
    ]);
  }

  void _open(BuildContext context, Doc a) {
    final note = TextEditingController(text: a.s('note'));
    showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        insetPadding: const EdgeInsets.all(12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Flexible(child: InteractiveViewer(child: Image.memory(attachmentBytes(a) ?? Uint8List(0), fit: BoxFit.contain))),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(children: [
              Text(dateStr(a.data['createdAt']), style: TextStyle(fontSize: 12, color: AppColors.muted)),
              const SizedBox(height: 6),
              TextField(controller: note, decoration: const InputDecoration(labelText: 'ملاحظة على الصورة')),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: FilledButton(
                    onPressed: () {
                      ref.read(attachmentsRepoProvider).setNote(a.id, note.text.trim());
                      Navigator.pop(context);
                    },
                    child: const Text('حفظ الملاحظة'),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(onPressed: () => Navigator.pop(context), child: const Text('إغلاق')),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}
