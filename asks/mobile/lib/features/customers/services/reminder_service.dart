// ASKS — Payment reminders (Customer screen "Send Reminder" + auto).
//
// Manual: opens the SMS app or WhatsApp with the message written; the
// shopkeeper presses send there.
// Auto: a customer can be set to get a reminder every N days while they owe
// money. Due reminders are sent as SMS directly (local plugin asks_sms,
// SEND_SMS permission) by the hourly background task (also while the app
// is closed, see background_reminders.dart) and when the app opens. A
// notification is shown for each one sent.

import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:asks/core/database/db_helper.dart';
import 'package:asks/core/notifications/notification_service.dart';
import 'package:asks/core/settings/app_settings.dart';
import 'package:asks/core/utils/money.dart';
import 'package:asks/features/customers/models/customer_model.dart';

enum ReminderChannel { sms, whatsapp }

class ReminderService {
  static const _sms = MethodChannel('asks/sms');

  /// Choices for auto reminders, in days (0 = off).
  static const autoChoices = [0, 1, 3, 7, 15, 30];

  static String autoLabel(int days) => switch (days) {
        0 => 'Off',
        1 => 'Every day',
        _ => 'Every $days days',
      };

  static const _shopSql = 'SELECT name, language FROM shop LIMIT 1';

  static const _dueSql = '''
SELECT customer_id, name, phone, credit_limit, current_balance,
       auto_reminder_days, last_reminder_at
FROM customer
WHERE auto_reminder_days > 0 AND archived = 0
  AND current_balance > 0
  AND phone IS NOT NULL AND trim(phone) <> ''
  AND (last_reminder_at IS NULL
       OR julianday('now') - julianday(last_reminder_at)
          >= auto_reminder_days - 0.01)
''';

  /// Pure: the reminder text in the shop's language.
  static String message({
    required String customerName,
    required String shopName,
    required int balancePaisa,
    String language = 'en',
  }) {
    final amount = formatRupees(balancePaisa);
    switch (language) {
      case 'ur':
        return 'السلام علیکم $customerName، $shopName کی طرف سے یاد دہانی: '
            'آپ کا بقایا $amount ہے۔ مہربانی فرما کر جلد ادا کریں۔ شکریہ';
      case 'roman_ur':
        return 'Assalam o Alaikum $customerName, $shopName ki taraf se yaad '
            'dihani: aap ka baqaya $amount hai. Meharbani farma kar jald '
            'ada karein. Shukriya';
      default:
        return 'Dear $customerName, this is a reminder from $shopName: your '
            'balance due is $amount. Kindly pay at your earliest. Thank you.';
    }
  }

  /// Pure: phone number for WhatsApp links (Pakistan "03xx" -> "923xx").
  static String internationalPhone(String phone) {
    var d = phone.replaceAll(RegExp(r'\D'), '');
    if (d.startsWith('00')) d = d.substring(2);
    if (d.startsWith('0')) d = '92${d.substring(1)}';
    return d;
  }

  Future<({String name, String language})> _shop() async {
    final db = await DbHelper.instance.database;
    final rows = await db.rawQuery(_shopSql);
    if (rows.isEmpty) return (name: 'our shop', language: 'en');
    return (
      name: rows.first['name'] as String,
      language: (rows.first['language'] as String?) ?? 'en',
    );
  }

  Future<String> messageFor(Customer c) async {
    final shop = await _shop();
    return message(
      customerName: c.name,
      shopName: shop.name,
      balancePaisa: c.balancePaisa,
      language: shop.language,
    );
  }

  Future<void> markSent(String customerId) async {
    final db = await DbHelper.instance.database;
    await db.rawUpdate(
        "UPDATE customer SET last_reminder_at = datetime('now') "
        'WHERE customer_id = ?',
        [customerId]);
  }

  /// Opens the SMS app / WhatsApp with [text]. Returns false when the app
  /// could not be opened.
  Future<bool> openApp({
    required Customer customer,
    required ReminderChannel channel,
    required String text,
  }) async {
    final phone = customer.phone?.trim() ?? '';
    if (phone.isEmpty) return false;
    final uri = channel == ReminderChannel.whatsapp
        ? Uri.parse('https://wa.me/${internationalPhone(phone)}'
            '?text=${Uri.encodeComponent(text)}')
        // Built by hand: Uri(queryParameters:) writes spaces as '+', which
        // many SMS apps show as-is ("Dear+Aslam").
        : Uri.parse('sms:${Uri.encodeComponent(phone.replaceAll(' ', ''))}'
            '?body=${Uri.encodeComponent(text)}');
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (ok) await markSent(customer.id);
    return ok;
  }

  Future<void> setAutoReminder(String customerId, int days) async {
    final db = await DbHelper.instance.database;
    await db.rawUpdate(
        'UPDATE customer SET auto_reminder_days = ? WHERE customer_id = ?',
        [days, customerId]);
  }

  Future<bool> hasSmsPermission() async {
    try {
      return await _sms.invokeMethod<bool>('hasPermission') ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> requestSmsPermission() async {
    try {
      return await _sms.invokeMethod<bool>('requestPermission') ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Customers whose auto reminder is due now.
  Future<List<Customer>> dueCustomers() async {
    final db = await DbHelper.instance.database;
    return (await db.rawQuery(_dueSql)).map(Customer.fromMap).toList();
  }

  static bool _running = false;

  /// Sends every due auto reminder as SMS and shows a notification for
  /// each. Without the SMS permission nothing is sent and one "reminders
  /// due" notification is shown instead. Safe when the app and the
  /// background task run at the same time: each reminder is claimed in the
  /// database first, so it is sent only once. [send] and [notify] are for
  /// tests.
  Future<AutoReminderResult> runAutoReminders({
    Future<void> Function(String phone, String text)? send,
    bool notify = true,
  }) async {
    if (_running) return const AutoReminderResult([], []);
    // Settings > Auto payment reminders off. (Tests pass [send].)
    if (send == null && !await AppSettings.autoRemindersEnabled()) {
      return const AutoReminderResult([], []);
    }
    _running = true;
    try {
      final due = await dueCustomers();
      if (due.isEmpty) return const AutoReminderResult([], []);

      var sender = send;
      if (sender == null) {
        if (!await hasSmsPermission()) {
          if (notify) {
            await NotificationService.remindersDue(
                [for (final c in due) c.name]);
          }
          return AutoReminderResult(const [], due);
        }
        sender = (phone, text) =>
            _sms.invokeMethod<bool>('send', {'phone': phone, 'text': text});
      }

      final db = await DbHelper.instance.database;
      final sent = <Customer>[];
      for (final c in due) {
        final before = await db.rawQuery(
            'SELECT last_reminder_at FROM customer WHERE customer_id = ?',
            [c.id]);
        final prev = before.first['last_reminder_at'] as String?;
        // Claim: only one runner wins this update.
        final claimed = await db.rawUpdate(
            "UPDATE customer SET last_reminder_at = datetime('now') "
            'WHERE customer_id = ? AND last_reminder_at IS ?',
            [c.id, prev]);
        if (claimed != 1) continue;
        try {
          await sender(c.phone!.trim(), await messageFor(c));
          sent.add(c);
          if (notify) {
            await NotificationService.reminderSent(
                customer: c.name, balancePaisa: c.balancePaisa);
          }
        } catch (_) {
          // Not sent: give the claim back, try again next time.
          await db.rawUpdate(
              'UPDATE customer SET last_reminder_at = ? WHERE customer_id = ?',
              [prev, c.id]);
        }
      }
      return AutoReminderResult(sent, const []);
    } finally {
      _running = false;
    }
  }
}

class AutoReminderResult {
  /// Reminders sent now.
  final List<Customer> sent;

  /// Due, but not sent because SMS permission is missing.
  final List<Customer> waiting;

  const AutoReminderResult(this.sent, this.waiting);
}
