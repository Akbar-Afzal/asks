// ASKS — Auto reminders while the app is closed (Android WorkManager).
// An hourly background task opens the local database, sends the reminders
// that are due (ReminderService) and shows a notification for each. Android
// keeps the task after the app is closed and after the phone restarts; it
// may run it a little late to save battery.

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'package:asks/core/database/db_helper.dart';
import 'package:asks/core/notifications/notification_service.dart';
import 'package:asks/features/customers/services/reminder_service.dart';

const autoReminderTask = 'asks.autoReminders';

/// Runs in a background isolate started by WorkManager.
@pragma('vm:entry-point')
void reminderCallbackDispatcher() {
  Workmanager().executeTask((task, _) async {
    WidgetsFlutterBinding.ensureInitialized();
    try {
      await NotificationService.init();
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      // Fresh install: wait until the app itself has created the database.
      if (prefs.getBool(DbHelper.readyKey) != true) return true;
      await ReminderService().runAutoReminders();
    } catch (_) {
      // Never crash the background task; the next run tries again.
    }
    return true;
  });
}

class BackgroundReminders {
  /// Called once at app start. Safe to call every time: the task is kept,
  /// not duplicated.
  static Future<void> schedule() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await Workmanager().initialize(reminderCallbackDispatcher);
      await Workmanager().registerPeriodicTask(
        autoReminderTask,
        autoReminderTask,
        frequency: const Duration(hours: 1),
        // First run after 15 minutes: the app finishes starting first.
        initialDelay: const Duration(minutes: 15),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
      );
    } catch (e) {
      debugPrint('Could not schedule background reminders: $e');
    }
  }
}
