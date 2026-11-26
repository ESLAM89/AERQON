import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum SyncStatus { synced, syncing, offline }

final syncStatusProvider = StreamProvider<SyncStatus>((ref) async* {
  final conn = Connectivity();
  final ctl = StreamController<SyncStatus>();
  var online = true;

  Future<void> check() async {
    if (!online) {
      ctl.add(SyncStatus.offline);
      return;
    }
    ctl.add(SyncStatus.syncing);
    try {
      await FirebaseFirestore.instance.waitForPendingWrites().timeout(const Duration(seconds: 8));
      ctl.add(SyncStatus.synced);
    } catch (_) {
      ctl.add(SyncStatus.syncing);
    }
  }

  bool isOn(List<ConnectivityResult> r) => r.any((e) => e != ConnectivityResult.none);
  online = isOn(await conn.checkConnectivity());
  final sub = conn.onConnectivityChanged.listen((r) {
    online = isOn(r);
    check();
  });
  final timer = Timer.periodic(const Duration(seconds: 20), (_) => check());
  ref.onDispose(() {
    sub.cancel();
    timer.cancel();
    ctl.close();
  });
  check();
  yield* ctl.stream;
});
