// ASKS — Phone notifications (payment reminders).
// Works in the app and in the background task (WorkManager), so each
// isolate calls init() before showing anything. Tapping a notification
// opens the app.

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'package:asks/core/utils/money.dart';

class NotificationService {
  NotificationService._();

  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static const _channel = AndroidNotificationDetails(
    'payment_reminders',
    'Payment reminders',
    channelDescription: 'Reminders sent to customers who owe money',
    importance: Importance.high,
    priority: Priority.high,
    // Re-showing the "due" notice every hour must not ring every hour.
    onlyAlertOnce: true,
  );
  static const _details = NotificationDetails(android: _channel);

  /// Fixed id: the "reminders due" notice replaces itself.
  static const _dueId = 1;

  static bool get _supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<void> init() async {
    if (_ready || !_supported) return;
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
      );
      _ready = true;
    } catch (_) {
      // No notifications (e.g. tests): reminders still work.
    }
  }

  /// Android 13+: asks once for permission to show notifications.
  static Future<bool> requestPermission() async {
    await init();
    if (!_ready) return false;
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    return await android?.requestNotificationsPermission() ?? false;
  }

  static Future<void> _show(int id, String title, String body) async {
    await init();
    if (!_ready) return;
    try {
      await _plugin.show(
          id: id, title: title, body: body, notificationDetails: _details);
    } catch (_) {
      // Notification permission off: nothing to show.
    }
  }

  /// One notification per reminder SMS sent automatically.
  static Future<void> reminderSent(
      {required String customer, required int balancePaisa}) {
    return _show(
      // Stable per customer and below 2^31.
      customer.hashCode & 0x3fffffff | 0x100,
      'Reminder sent to $customer',
      'Auto reminder SMS sent: ${formatRupees(balancePaisa)} due.',
    );
  }

  /// Reminders are due but could not be sent (no SMS permission).
  static Future<void> remindersDue(List<String> customers) {
    if (customers.isEmpty) return Future.value();
    final names = customers.length <= 3
        ? customers.join(', ')
        : '${customers.take(3).join(', ')} +${customers.length - 3} more';
    return _show(
      _dueId,
      '${customers.length} payment reminder${customers.length == 1 ? '' : 's'} due',
      '$names. Open ASKS to send, or allow SMS for auto reminders.',
    );
  }
}
