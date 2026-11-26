import 'package:shared_preferences/shared_preferences.dart';

/// A clock that never goes backwards. If the user rolls the phone date back to stretch
/// a trial, [now] keeps returning the latest time ever seen and [tampered] becomes true.
class TrustedClock {
  static const _k = 'aerqon_last_seen_ms';
  static SharedPreferences? _p;
  static int _last = 0;
  static bool tampered = false;

  static Future<void> init() async {
    _p = await SharedPreferences.getInstance();
    _last = _p!.getInt(_k) ?? 0;
    final n = DateTime.now().millisecondsSinceEpoch;
    if (n < _last - const Duration(minutes: 5).inMilliseconds) tampered = true;
    now();
  }

  static DateTime now() {
    final n = DateTime.now().millisecondsSinceEpoch;
    if (n > _last) {
      _last = n;
      _p?.setInt(_k, n);
    }
    return DateTime.fromMillisecondsSinceEpoch(_last);
  }
}
