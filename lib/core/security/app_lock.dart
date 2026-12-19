import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/auth/data/auth_repository.dart';
import '../theme/app_colors.dart';
import '../widgets/app_widgets.dart';

/// App lock on this device: a PIN (stored salted + hashed, never in clear) and optionally Face ID /
/// fingerprint. Locks at start and when the app comes back after [timeoutSec] in the background.
class LockState {
  const LockState({this.enabled = false, this.locked = false, this.bio = false, this.timeoutSec = 60, this.failures = 0, this.waitUntil, this.pinLength = 4});
  final bool enabled, locked, bio;
  final int timeoutSec, failures, pinLength;
  final DateTime? waitUntil;
  LockState copy({bool? enabled, bool? locked, bool? bio, int? timeoutSec, int? failures, DateTime? waitUntil, bool clearWait = false, int? pinLength}) => LockState(
        pinLength: pinLength ?? this.pinLength,
        enabled: enabled ?? this.enabled,
        locked: locked ?? this.locked,
        bio: bio ?? this.bio,
        timeoutSec: timeoutSec ?? this.timeoutSec,
        failures: failures ?? this.failures,
        waitUntil: clearWait ? null : (waitUntil ?? this.waitUntil),
      );
}

String hashPin(String salt, String pin) => sha256.convert(utf8.encode('$salt:$pin')).toString();

class AppLockController extends Notifier<LockState> {
  static const _kEnabled = 'lock.enabled', _kHash = 'lock.hash', _kSalt = 'lock.salt', _kBio = 'lock.bio', _kTimeout = 'lock.timeout', _kLen = 'lock.len';
  final _auth = LocalAuthentication();
  DateTime? _hiddenAt;

  @override
  LockState build() {
    _load();
    return const LockState();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    final enabled = (p.getBool(_kEnabled) ?? false) && (p.getString(_kHash) ?? '').isNotEmpty;
    state = LockState(
        enabled: enabled, locked: enabled, bio: p.getBool(_kBio) ?? false, timeoutSec: p.getInt(_kTimeout) ?? 60, pinLength: p.getInt(_kLen) ?? 4);
    if (enabled && state.bio) await unlockWithBiometrics();
  }

  Future<bool> biometricsAvailable() async {
    try {
      return await _auth.isDeviceSupported() && await _auth.canCheckBiometrics;
    } catch (_) {
      return false;
    }
  }

  Future<void> setPin(String pin) async {
    final p = await SharedPreferences.getInstance();
    final salt = base64Url.encode(List<int>.generate(16, (_) => Random.secure().nextInt(256)));
    await p.setString(_kSalt, salt);
    await p.setString(_kHash, hashPin(salt, pin));
    await p.setInt(_kLen, pin.length);
    await p.setBool(_kEnabled, true);
    state = state.copy(enabled: true, locked: false, failures: 0, clearWait: true, pinLength: pin.length);
  }

  Future<void> disable() async {
    final p = await SharedPreferences.getInstance();
    for (final k in [_kEnabled, _kHash, _kSalt, _kBio, _kLen]) {
      await p.remove(k);
    }
    state = const LockState();
  }

  Future<void> setBiometrics(bool on) async {
    if (on && !await biometricsAvailable()) throw 'الجهاز لا يدعم البصمة / بصمة الوجه أو لم يتم تسجيلها في إعدادات الموبايل';
    if (on && !await _bioPrompt('تأكيد تفعيل الدخول بالبصمة')) return;
    (await SharedPreferences.getInstance()).setBool(_kBio, on);
    state = state.copy(bio: on);
  }

  Future<void> setTimeout(int sec) async {
    (await SharedPreferences.getInstance()).setInt(_kTimeout, sec);
    state = state.copy(timeoutSec: sec);
  }

  Future<bool> _bioPrompt(String reason) async {
    try {
      return await _auth.authenticate(localizedReason: reason, biometricOnly: true, persistAcrossBackgrounding: true);
    } catch (_) {
      return false;
    }
  }

  Future<void> unlockWithBiometrics() async {
    if (!state.locked || !state.bio) return;
    if (await _bioPrompt('افتح AERQON')) state = state.copy(locked: false, failures: 0, clearWait: true);
  }

  /// Returns null on success, or an Arabic error. After 5 wrong PINs waits 30 s, doubling each time.
  Future<String?> unlockWithPin(String pin) async {
    final now = DateTime.now();
    if (state.waitUntil != null && now.isBefore(state.waitUntil!)) {
      return 'انتظر ${state.waitUntil!.difference(now).inSeconds} ثانية';
    }
    final p = await SharedPreferences.getInstance();
    if (hashPin(p.getString(_kSalt) ?? '', pin) == p.getString(_kHash)) {
      state = state.copy(locked: false, failures: 0, clearWait: true);
      return null;
    }
    final f = state.failures + 1;
    final wait = f >= 5 ? now.add(Duration(seconds: 30 * (1 << (f - 5).clamp(0, 5)))) : null;
    state = state.copy(failures: f, waitUntil: wait);
    return wait == null ? 'الرمز غير صحيح (${5 - f} محاولات متبقية)' : 'الرمز غير صحيح. انتظر ${wait.difference(now).inSeconds} ثانية';
  }

  Future<bool> verifyPin(String pin) async {
    final p = await SharedPreferences.getInstance();
    return hashPin(p.getString(_kSalt) ?? '', pin) == p.getString(_kHash);
  }

  void onHidden() => _hiddenAt ??= DateTime.now();

  void onResumed() {
    final at = _hiddenAt;
    _hiddenAt = null;
    if (state.enabled && !state.locked && at != null && DateTime.now().difference(at).inSeconds >= state.timeoutSec) {
      state = state.copy(locked: true);
      unlockWithBiometrics();
    }
  }
}

final appLockProvider = NotifierProvider<AppLockController, LockState>(AppLockController.new);

/// Wraps the whole app (MaterialApp.builder): shows the lock screen over everything while locked.
class AppLockGate extends ConsumerStatefulWidget {
  const AppLockGate({super.key, required this.child});
  final Widget child;
  @override
  ConsumerState<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<AppLockGate> {
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(
      onHide: () => ref.read(appLockProvider.notifier).onHidden(),
      onPause: () => ref.read(appLockProvider.notifier).onHidden(),
      onResume: () => ref.read(appLockProvider.notifier).onResumed(),
    );
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appLockProvider);
    final signedIn = ref.watch(authStateProvider).valueOrNull != null;
    return Stack(children: [
      widget.child,
      if (s.enabled && s.locked && signedIn) const Positioned.fill(child: _LockScreen()),
    ]);
  }
}

/// PIN pad (no text field: the lock sits above the navigator, where text fields cannot open overlays).
class PinPad extends StatelessWidget {
  const PinPad({super.key, required this.value, required this.onChanged, this.length = 6, this.extra});
  final String value;
  final ValueChanged<String> onChanged;
  final int length;
  final Widget? extra; // bottom-left key (e.g. biometrics)

  @override
  Widget build(BuildContext context) {
    // keys scale with the screen: big round buttons on phones, capped on tablets
    final d = ((MediaQuery.sizeOf(context).width - 48) / 3 - 22).clamp(64.0, 92.0);
    final gap = d * 0.14;
    Widget key(String label, {VoidCallback? onTap, Widget? child}) => Padding(
          padding: EdgeInsets.symmetric(horizontal: gap, vertical: gap * 0.7),
          child: SizedBox(
            width: d,
            height: d,
            child: Material(
              color: child == null && label.isNotEmpty ? AppColors.ink.withValues(alpha: 0.07) : Colors.transparent,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                child: Center(
                    child: child ?? Text(label, style: TextStyle(fontSize: d * 0.42, fontWeight: FontWeight.w700, color: AppColors.ink))),
              ),
            ),
          ),
        );
    Widget blank([Widget? c]) => Padding(
          padding: EdgeInsets.symmetric(horizontal: gap, vertical: gap * 0.7),
          child: SizedBox(width: d, height: d, child: c),
        );
    void tap(String d) {
      if (value.length < length) {
        HapticFeedback.selectionClick();
        onChanged(value + d);
      }
    }

    return Directionality(
      textDirection: TextDirection.ltr,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < length; i++)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 9),
              width: 18,
              height: 18,
              decoration: BoxDecoration(shape: BoxShape.circle, color: i < value.length ? AppColors.blue : AppColors.border),
            ),
        ]),
        const SizedBox(height: 28),
        for (final row in const [['1', '2', '3'], ['4', '5', '6'], ['7', '8', '9']])
          Row(mainAxisSize: MainAxisSize.min, children: [for (final d in row) key(d, onTap: () => tap(d))]),
        Row(mainAxisSize: MainAxisSize.min, children: [
          blank(extra),
          key('0', onTap: () => tap('0')),
          key('', onTap: value.isEmpty ? null : () => onChanged(value.substring(0, value.length - 1)), child: Icon(Icons.backspace_outlined, size: d * 0.36, color: AppColors.muted)),
        ]),
      ]),
    );
  }
}

class _LockScreen extends ConsumerStatefulWidget {
  const _LockScreen();
  @override
  ConsumerState<_LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<_LockScreen> {
  String _pin = '';
  String? _err;

  Future<void> _changed(String v) async {
    setState(() {
      _pin = v;
      _err = null;
    });
    if (v.length == ref.read(appLockProvider).pinLength) {
      final err = await ref.read(appLockProvider.notifier).unlockWithPin(v);
      if (err != null && mounted) {
        setState(() {
          _pin = '';
          _err = err;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appLockProvider);
    return Material(
      color: AppColors.bg,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const BrandMark(size: 56),
              const SizedBox(height: 14),
              Text('أدخل رمز الدخول', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.ink)),
              const SizedBox(height: 6),
              SizedBox(height: 20, child: Text(_err ?? '', style: const TextStyle(color: AppColors.danger))),
              const SizedBox(height: 10),
              PinPad(
                value: _pin,
                length: s.pinLength,
                onChanged: _changed,
                extra: s.bio
                    ? IconButton(
                        onPressed: () => ref.read(appLockProvider.notifier).unlockWithBiometrics(),
                        icon: Icon(Icons.fingerprint_rounded, size: 34, color: AppColors.blue),
                      )
                    : null,
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: () async {
                  await ref.read(appLockProvider.notifier).disable();
                  await ref.read(authRepositoryProvider).signOut();
                },
                child: const Text('نسيت الرمز؟ تسجيل الخروج'),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Settings: turn the lock on with a new PIN, change it, biometrics, timeout, turn off.
class AppLockSettingsPage extends ConsumerStatefulWidget {
  const AppLockSettingsPage({super.key});
  @override
  ConsumerState<AppLockSettingsPage> createState() => _AppLockSettingsPageState();
}

class _AppLockSettingsPageState extends ConsumerState<AppLockSettingsPage> {
  Future<String?> _askPin(String title) => showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        builder: (_) => _PinEntrySheet(title: title),
      );

  Future<void> _newPin() async {
    final a = await _askPin('اختر رمزاً من 4 إلى 6 أرقام');
    if (a == null || !mounted) return;
    final b = await _askPin('أعد إدخال الرمز للتأكيد');
    if (b == null || !mounted) return;
    if (a != b) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('الرمزان غير متطابقين'), backgroundColor: AppColors.danger));
      return;
    }
    await ref.read(appLockProvider.notifier).setPin(a);
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تفعيل قفل التطبيق')));
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appLockProvider);
    final c = ref.read(appLockProvider.notifier);
    return NavyScaffold(
      title: 'قفل التطبيق',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Panel(
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: s.enabled,
            title: const Text('قفل التطبيق برمز', style: TextStyle(fontWeight: FontWeight.w800)),
            subtitle: const Text('يُطلب الرمز عند فتح التطبيق وعند الرجوع إليه'),
            onChanged: (v) async {
              if (v) return _newPin();
              final pin = await _askPin('أدخل الرمز الحالي لإلغاء القفل');
              if (pin != null && await c.verifyPin(pin)) await c.disable();
            },
          ),
        ),
        if (s.enabled) ...[
          Panel(
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: s.bio,
              title: const Text('الدخول بالبصمة / بصمة الوجه (Face ID)'),
              onChanged: (v) async {
                try {
                  await c.setBiometrics(v);
                } catch (e) {
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'), backgroundColor: AppColors.danger));
                }
              },
            ),
          ),
          Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('القفل بعد الخروج من التطبيق بـ', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 0, label: Text('فوراً')),
                  ButtonSegment(value: 60, label: Text('دقيقة')),
                  ButtonSegment(value: 300, label: Text('5 دقائق')),
                  ButtonSegment(value: 900, label: Text('15 دقيقة')),
                ],
                selected: {s.timeoutSec},
                onSelectionChanged: (v) => c.setTimeout(v.first),
              ),
            ]),
          ),
          POutlinedButton(onPressed: _newPin, child: const Text('تغيير الرمز')),
        ],
      ]),
    );
  }
}

class _PinEntrySheet extends StatefulWidget {
  const _PinEntrySheet({required this.title});
  final String title;
  @override
  State<_PinEntrySheet> createState() => _PinEntrySheetState();
}

class _PinEntrySheetState extends State<_PinEntrySheet> {
  String _pin = '';
  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(widget.title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.ink)),
            const SizedBox(height: 16),
            PinPad(value: _pin, onChanged: (v) => setState(() => _pin = v)),
            const SizedBox(height: 8),
            PFilledButton(onPressed: _pin.length < 4 ? null : () => Navigator.pop(context, _pin), child: const Text('تم')),
          ]),
        ),
      );
}
