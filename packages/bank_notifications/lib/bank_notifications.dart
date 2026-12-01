/// Bank / e-wallet notification capture (Android NotificationListenerService).
library;

import 'package:flutter/services.dart';

/// A notification waiting in the native queue.
class PendingNotification {
  const PendingNotification({required this.id, required this.pkg, required this.title, required this.text, required this.time});

  factory PendingNotification.fromMap(Map<Object?, Object?> m) => PendingNotification(
        id: '${m['id'] ?? ''}',
        pkg: '${m['pkg'] ?? ''}',
        title: '${m['title'] ?? ''}',
        text: '${m['text'] ?? ''}',
        time: (m['time'] as num?)?.toInt() ?? 0,
      );

  final String id;

  /// Package name of the app that posted it.
  final String pkg;
  final String title;
  final String text;

  /// Epoch ms when it was posted.
  final int time;
}

class BankNotifications {
  static const _methods = MethodChannel('io.github.williamdomm/bank_notifications');
  static const _events = EventChannel('io.github.williamdomm/bank_notifications/events');

  /// Whether the user granted notification access to the app.
  Future<bool> isEnabled() async => await _methods.invokeMethod<bool>('isEnabled') ?? false;

  /// Opens the system screen where notification access is granted.
  Future<void> openSettings() => _methods.invokeMethod<void>('openSettings');

  /// Notifications captured since the last [remove], oldest first.
  Future<List<PendingNotification>> getPending() async {
    final list = await _methods.invokeListMethod<Map<Object?, Object?>>('getPending') ?? const [];
    return list.map(PendingNotification.fromMap).toList();
  }

  /// Removes handled notifications from the queue.
  Future<void> remove(List<String> ids) => _methods.invokeMethod<void>('remove', {'ids': ids});

  /// Fires when a notification is queued while the app is running.
  Stream<void> get onNotification => _events.receiveBroadcastStream().map((_) {});
}
