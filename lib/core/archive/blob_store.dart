import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// Files kept inside Firestore, for the free (Spark) plan where Cloud Storage is not available.
/// A file is split into chunks of [chunkSize] bytes stored as Firestore bytes in
/// stations/{tenant}/{blobCollection}/{fileId}_{i}; the index document lives elsewhere and keeps
/// `chunks` and `size`.
class BlobStore {
  const BlobStore(this.tenantId, this.blobCollection);
  final String tenantId, blobCollection;

  /// Below the 1 MiB document limit, with room for the other fields.
  static const chunkSize = 900 * 1024;

  CollectionReference<Map<String, dynamic>> get _col => FirebaseFirestore
      .instance
      .collection('stations')
      .doc(tenantId)
      .collection(blobCollection);

  /// Writes the chunks of [bytes] for [fileId]; returns the number of chunks.
  Future<int> put(String fileId, Uint8List bytes, String uid) async {
    final n = (bytes.length / chunkSize).ceil().clamp(1, 1 << 20);
    for (var i = 0; i < n; i++) {
      final end = ((i + 1) * chunkSize).clamp(0, bytes.length);
      await _col.doc('${fileId}_$i').set({
        'fileId': fileId,
        'i': i,
        'data': Blob(Uint8List.sublistView(bytes, i * chunkSize, end)),
        'createdBy': uid,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
    return n;
  }

  Future<Uint8List> get(String fileId, int chunks) async {
    final out = BytesBuilder(copy: false);
    for (var i = 0; i < chunks; i++) {
      final d = await _col.doc('${fileId}_$i').get();
      final b = d.data()?['data'];
      if (b is! Blob) throw 'الملف ناقص (جزء ${i + 1} من $chunks)';
      out.add(b.bytes);
    }
    return out.toBytes();
  }
}

/// Opens / saves a file the user downloaded from the archive.
/// Windows / desktop: saved in Downloads and opened (returns that path); phones: share sheet (returns null).
Future<String?> openBytes(String name, Uint8List bytes, String mime) async {
  if (kIsWeb) {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, name: name, mimeType: mime)],
        fileNameOverrides: [name],
      ),
    );
    return null;
  }
  if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
    final dir =
        await getDownloadsDirectory() ??
        await getApplicationDocumentsDirectory();
    final f = File('${dir.path}${Platform.pathSeparator}$name');
    await f.writeAsBytes(bytes);
    await launchUrl(Uri.file(f.path));
    return f.path;
  }
  final dir = await getTemporaryDirectory();
  final f = File('${dir.path}/$name');
  await f.writeAsBytes(bytes);
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(f.path, mimeType: mime)],
      subject: name,
    ),
  );
  return null;
}
