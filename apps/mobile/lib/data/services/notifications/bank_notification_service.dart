import 'dart:io';

import 'package:bank_notifications/bank_notifications.dart';

/// Thin wrapper around the `bank_notifications` plugin. On platforms without notification
/// access (iOS) every call is a harmless no-op (FR-027).
class BankNotificationService {
  BankNotificationService([BankNotifications? plugin]) : _plugin = plugin ?? BankNotifications();

  final BankNotifications _plugin;
  bool get supported => Platform.isAndroid;

  /// Fires when a new notification was queued while the app is running.
  Stream<void> get onNotification => supported ? _plugin.onNotification : const Stream.empty();

  /// null = unknown (plugin failed).
  Future<bool?> isEnabled() async {
    if (!supported) return false;
    try {
      return await _plugin.isEnabled();
    } catch (_) {
      return null;
    }
  }

  Future<void> openSettings() async {
    if (supported) await _plugin.openSettings();
  }

  Future<List<PendingNotification>> pending() async {
    if (!supported) return const [];
    try {
      return await _plugin.getPending();
    } catch (_) {
      return const [];
    }
  }

  Future<void> remove(Iterable<String> ids) async {
    if (!supported || ids.isEmpty) return;
    try {
      await _plugin.remove(ids.toList());
    } catch (_) {}
  }
}
