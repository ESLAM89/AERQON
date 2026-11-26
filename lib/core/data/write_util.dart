import 'dart:async';

import 'package:flutter/foundation.dart';

/// Last background write error (e.g. permission denied after we already returned offline).
final ValueNotifier<String?> syncError = ValueNotifier(null);

/// Waits for a Firestore write for at most 1.5s. Offline, the write is already saved in the
/// local queue and syncs by itself, so the screen must not hang waiting for the server.
Future<void> softWait(Future<void> write) {
  final c = Completer<void>();
  write.then((_) {
    if (!c.isCompleted) c.complete();
  }, onError: (Object e, StackTrace s) {
    if (!c.isCompleted) {
      c.completeError(e, s);
    } else {
      syncError.value = '$e';
    }
  });
  Timer(const Duration(milliseconds: 1500), () {
    if (!c.isCompleted) c.complete();
  });
  return c.future;
}
