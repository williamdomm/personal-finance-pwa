import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../data/repositories/settings_repository.dart';
import '../../../data/services/device_auth/device_auth_service.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';

/// App lock (FR-098): with the setting on, the app opens locked and locks again after
/// [relockAfter] in the background; fingerprint / face (or the phone's PIN) unlocks it.
/// Wraps the navigator (MaterialApp.builder), so it covers every screen and sheet.
class AppLock extends StatefulWidget {
  const AppLock({super.key, required this.child});
  final Widget child;

  static const relockAfter = Duration(seconds: 30);

  @override
  State<AppLock> createState() => _AppLockState();
}

class _AppLockState extends State<AppLock> with WidgetsBindingObserver {
  late bool _locked = context.read<SettingsRepository>().appLock;
  bool _authenticating = false;
  DateTime? _leftAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_locked) WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The system prompt itself sends the app to the background: ignore that.
    if (_authenticating) return;
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _leftAt ??= DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final away = _leftAt == null ? Duration.zero : DateTime.now().difference(_leftAt!);
      _leftAt = null;
      if (context.read<SettingsRepository>().appLock && (_locked || away >= AppLock.relockAfter)) {
        setState(() => _locked = true);
        _unlock();
      }
    }
  }

  Future<void> _unlock() async {
    if (_authenticating || !mounted) return;
    _authenticating = true;
    final ok = await context.read<DeviceAuthService>().authenticate(context.l.lockReason);
    _authenticating = false;
    if (ok && mounted) setState(() => _locked = false);
  }

  @override
  Widget build(BuildContext context) {
    // Turning the setting off elsewhere unlocks at once.
    final enabled = context.select<SettingsRepository, bool>((s) => s.appLock);
    final locked = _locked && enabled;
    return Stack(children: [
      // Keep the app alive underneath, but hide it from view and from touches.
      Offstage(offstage: locked, child: widget.child),
      if (locked) Positioned.fill(child: _LockScreen(onUnlock: _unlock)),
    ]);
  }
}

class _LockScreen extends StatelessWidget {
  const _LockScreen({required this.onUnlock});
  final VoidCallback onUnlock;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return Material(
      color: context.colors.surface,
      child: SafeArea(
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(gradient: context.fin.hero, borderRadius: BorderRadius.circular(26)),
              child: const Icon(Icons.lock_rounded, color: Colors.white, size: 40),
            ),
            const SizedBox(height: 20),
            Text(l.lockLocked, style: context.text.titleMedium),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: onUnlock,
              icon: const Icon(Icons.fingerprint_rounded),
              label: Text(l.lockUnlock),
            ),
          ]),
        ),
      ),
    );
  }
}
