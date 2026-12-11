// ASKS — Settings (gear button on the Dashboard).
//   Appearance: Light / Dark, text size. ("Phone" was removed: on a phone
//   in dark mode it looked exactly like Dark.)
//   Language: the app's screens (English / Urdu) and the Ask chatbot
//   (English / Roman Urdu / Urdu).
//   Voice & reminders: spoken replies, automatic Udhaar reminders.
//   Shop (Owner): shop profile and language.
//   Security: change my PIN.
//   Backup & Restore (Owner): copy all data out (share to Google Drive /
//   WhatsApp / email, or save on the phone) and put a backup back.
//   About.

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/backup/backup_service.dart';
import '../../../core/database/db_helper.dart';
import '../../../core/i18n/tr.dart';
import '../../../core/session/session.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ui_kit.dart';
import '../../auth/models/user_model.dart';
import '../../auth/screens/login_screen.dart';
import '../../auth/services/auth_service.dart';
import '../services/settings_service.dart';
import 'shop_profile_screen.dart';

class SettingsScreen extends StatefulWidget {
  final UserModel user;

  const SettingsScreen({super.key, required this.user});

  static const appVersion = '0.1.0';

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _settings = AppSettings.instance;
  final _backup = BackupService();
  bool _busy = false;
  String? _shopLanguage;

  UserModel get _user => widget.user;

  @override
  void initState() {
    super.initState();
    _settings.addListener(_changed);
    _loadShop();
  }

  @override
  void dispose() {
    _settings.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _loadShop() async {
    try {
      final shop = await SettingsService().loadShop();
      if (mounted) setState(() => _shopLanguage = shop.language);
    } catch (_) {}
  }

  void _say(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  static String _two(int n) => n.toString().padLeft(2, '0');

  static String _when(DateTime t) =>
      '${t.day}/${t.month}/${t.year}, ${_two(t.hour)}:${_two(t.minute)}';

  // ---------------------------------------------------------------- PIN

  Future<void> _changePin() async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => _ChangePinDialog(user: _user),
    );
    if (changed == true) _say('PIN changed');
  }

  // ------------------------------------------------------------- Backup

  Future<void> _runBusy(Future<void> Function() job) async {
    setState(() => _busy = true);
    try {
      await job();
    } on BackupException catch (e) {
      if (mounted) _say(e.message);
    } catch (e) {
      if (mounted) _say('Something went wrong: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _backupNow() async {
    final how = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                  'Keep the backup off this phone, so it is safe if the '
                  'phone is lost.',
                  style: TextStyle(fontSize: 15)),
            ),
            ListTile(
              leading: const Icon(Icons.share_rounded),
              title: const Text('Share',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
              subtitle: const Text('Google Drive, WhatsApp, Email...'),
              onTap: () => Navigator.pop(ctx, 'share'),
            ),
            ListTile(
              leading: const Icon(Icons.save_alt_rounded),
              title: const Text('Save on phone',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
              subtitle: const Text('Choose a folder, e.g. Downloads'),
              onTap: () => Navigator.pop(ctx, 'save'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (how == null || !mounted) return;

    await _runBusy(() async {
      final dir = Directory(
          '${(await getTemporaryDirectory()).path}${Platform.pathSeparator}backups');
      final file = await _backup.createBackup(dir);
      final name = file.uri.pathSegments.last;
      var done = false;
      if (how == 'share') {
        final result = await SharePlus.instance.share(ShareParams(
          files: [XFile(file.path, mimeType: 'application/octet-stream')],
          fileNameOverrides: [name],
          subject: 'ASKS backup',
          text: 'ASKS backup $name',
        ));
        done = result.status != ShareResultStatus.dismissed;
      } else {
        final saved = await FilePicker.saveFile(
          dialogTitle: 'Save ASKS backup',
          fileName: name,
          bytes: await file.readAsBytes(),
        );
        done = saved != null;
      }
      if (!done) return;
      await _settings.markBackedUp(DateTime.now());
      if (mounted) _say('Backup ready: $name');
    });
  }

  Future<void> _restore() async {
    final picked = await FilePicker.pickFile(dialogTitle: 'Choose ASKS backup');
    if (picked == null || !mounted) return;

    String? tempPath;
    BackupInfo? info;
    await _runBusy(() async {
      // Work on our own copy: the picked file may be a content:// link.
      final dir = await getTemporaryDirectory();
      final temp = File(
          '${dir.path}${Platform.pathSeparator}restore-${DateTime.now().millisecondsSinceEpoch}.db');
      await temp.writeAsBytes(await picked.readAsBytes(), flush: true);
      tempPath = temp.path;
      info = await _backup.inspect(temp.path);
    });
    if (info == null || tempPath == null || !mounted) return;

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _ConfirmRestoreDialog(info: info!),
    );
    if (ok != true || !mounted) return;

    var restored = false;
    await _runBusy(() async {
      await _backup.restore(tempPath!,
          safetyDir: await getApplicationDocumentsDirectory());
      restored = true;
    });
    try {
      await File(tempPath!).delete();
    } catch (_) {}
    if (!restored || !mounted) return;

    // The restored data may have other people and PINs: log in again.
    Session.current = null;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.check_circle_rounded,
            color: AppColors.cash, size: 48),
        title: const Text('Backup restored'),
        content: Text('Data of "${info!.shopName}" is back on this phone. '
            'Log in with that shop\'s name and PIN.'),
        actions: [
          FilledButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
        ],
      ),
    );
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  // -------------------------------------------------------------- Shop

  Future<void> _openShopProfile() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ShopProfileScreen(owner: _user)),
    );
    if (saved == true && mounted) {
      _say('Shop profile saved');
      _loadShop();
    }
  }

  // ------------------------------------------------------------- Build

  Widget _themePicker() {
    return SegmentedButton<ThemeMode>(
      segments: [
        ButtonSegment(
            value: ThemeMode.light,
            icon: const Icon(Icons.light_mode_rounded),
            label: Text('Light'.tr)),
        ButtonSegment(
            value: ThemeMode.dark,
            icon: const Icon(Icons.dark_mode_rounded),
            label: Text('Dark'.tr)),
      ],
      selected: {
        _settings.themeMode == ThemeMode.dark ? ThemeMode.dark : ThemeMode.light
      },
      showSelectedIcon: false,
      onSelectionChanged: (s) => _settings.setThemeMode(s.first),
    );
  }

  Widget _textSizePicker() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final e in AppSettings.textScales.entries)
          ChoiceChip(
            label: Text(e.value.tr),
            selected: _settings.textScale == e.key,
            onSelected: (_) => _settings.setTextScale(e.key),
          ),
      ],
    );
  }

  Widget _languagePicker() {
    return SegmentedButton<String>(
      segments: [
        for (final e in AppSettings.appLanguages.entries)
          ButtonSegment(
              value: e.key,
              icon: const Icon(Icons.translate_rounded),
              label: Text(e.value)),
      ],
      selected: {_settings.appLanguage},
      showSelectedIcon: false,
      onSelectionChanged: (s) => _settings.setAppLanguage(s.first),
    );
  }

  Widget _assistantLanguagePicker() {
    final current = _settings.assistantLanguage ?? _shopLanguage ?? 'en';
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final e in AppSettings.assistantLanguages.entries)
          ChoiceChip(
            avatar: const Icon(Icons.record_voice_over_rounded, size: 18),
            label: Text(e.value),
            selected: current == e.key,
            onSelected: (_) => _settings.setAssistantLanguage(e.key),
          ),
      ],
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 8),
        child: Text(text.tr,
            style: TextStyle(fontSize: 15, color: AppColors.muted)),
      );

  @override
  Widget build(BuildContext context) {
    final last = _settings.lastBackupAt;
    final staleBackup =
        last == null || DateTime.now().difference(last).inDays >= 7;
    return Scaffold(
      appBar: AppBar(title: Text('Settings'.tr)),
      body: AbsorbPointer(
        absorbing: _busy,
        child: Stack(
          children: [
            ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                SectionCard(
                  title: 'Appearance'.tr,
                  icon: Icons.palette_rounded,
                  children: [
                    _label('Theme'),
                    _themePicker(),
                    const SizedBox(height: 14),
                    _label('Text size'),
                    _textSizePicker(),
                  ],
                ),
                SectionCard(
                  title: 'Language'.tr,
                  icon: Icons.translate_rounded,
                  color: const Color(0xFF3949AB),
                  children: [
                    _label('App language'),
                    _languagePicker(),
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text('All screens, buttons and menus'.tr,
                          style:
                              TextStyle(fontSize: 13, color: AppColors.muted)),
                    ),
                    const SizedBox(height: 14),
                    _label('Ask chatbot language'),
                    _assistantLanguagePicker(),
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text('What it hears, writes and speaks'.tr,
                          style:
                              TextStyle(fontSize: 13, color: AppColors.muted)),
                    ),
                  ],
                ),
                SectionCard(
                  title: 'Voice & reminders'.tr,
                  icon: Icons.record_voice_over_rounded,
                  color: const Color(0xFFD81B60),
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('Speak replies'.tr,
                          style: const TextStyle(fontSize: 17)),
                      subtitle: Text('Phone says back what it understood'.tr),
                      value: _settings.voiceReplies,
                      onChanged: _settings.setVoiceReplies,
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('Auto payment reminders'.tr,
                          style: const TextStyle(fontSize: 17)),
                      subtitle: Text(
                          'Send Udhaar reminders to customers when due'.tr),
                      value: _settings.autoReminders,
                      onChanged: _settings.setAutoReminders,
                    ),
                  ],
                ),
                if (_user.isOwner)
                  SectionCard(
                    title: 'Shop'.tr,
                    icon: Icons.storefront_rounded,
                    color: AppColors.udhaar,
                    children: [
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.edit_note_rounded),
                        title: Text('Shop profile'.tr,
                            style: const TextStyle(fontSize: 17)),
                        subtitle: Text('Name, owner, phone, address, language'
                            '${_shopLanguage == null ? '' : ' · ${SettingsService.languages[_shopLanguage] ?? _shopLanguage}'}'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: _openShopProfile,
                      ),
                    ],
                  ),
                SectionCard(
                  title: 'Security'.tr,
                  icon: Icons.lock_rounded,
                  color: AppColors.bank,
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.pin_rounded),
                      title: Text('Change my PIN'.tr,
                          style: const TextStyle(fontSize: 17)),
                      subtitle: Text('Logged in as ${_user.name} '
                          '(${_user.roleLabel})'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _changePin,
                    ),
                  ],
                ),
                if (_user.isOwner)
                  SectionCard(
                    title: 'Backup & Restore'.tr,
                    icon: Icons.backup_rounded,
                    color: const Color(0xFF00838F),
                    children: [
                      Row(children: [
                        Icon(
                            staleBackup
                                ? Icons.warning_amber_rounded
                                : Icons.check_circle_rounded,
                            size: 20,
                            color: staleBackup
                                ? AppColors.udhaar
                                : AppColors.cash),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                              last == null
                                  ? 'No backup made yet'
                                  : 'Last backup: ${_when(last)}',
                              style: const TextStyle(fontSize: 15)),
                        ),
                      ]),
                      const SizedBox(height: 6),
                      Text(
                          'All data is only on this phone. Make a backup '
                          'every week and keep it on Google Drive or another '
                          'phone.',
                          style:
                              TextStyle(fontSize: 14, color: AppColors.muted)),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 54,
                        child: FilledButton.icon(
                          onPressed: _backupNow,
                          icon: const Icon(Icons.cloud_upload_rounded),
                          label: Text('Back up now'.tr),
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 54,
                        child: OutlinedButton.icon(
                          onPressed: _restore,
                          icon: const Icon(Icons.restore_rounded),
                          label: Text('Restore from backup'.tr),
                        ),
                      ),
                    ],
                  ),
                SectionCard(
                  title: 'About'.tr,
                  icon: Icons.info_rounded,
                  color: const Color(0xFF6D4C9F),
                  children: [
                    const KeyValueRow('App', 'ASKS Smart Khata'),
                    const KeyValueRow('Version', SettingsScreen.appVersion),
                    const KeyValueRow(
                        'Data version', 'v${DbHelper.schemaVersion}'),
                    const KeyValueRow('Data kept', 'On this phone only'),
                  ],
                ),
              ],
            ),
            if (_busy)
              const Positioned.fill(
                child: ColoredBox(
                  color: Color(0x55000000),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ChangePinDialog extends StatefulWidget {
  final UserModel user;

  const _ChangePinDialog({required this.user});

  @override
  State<_ChangePinDialog> createState() => _ChangePinDialogState();
}

class _ChangePinDialogState extends State<_ChangePinDialog> {
  final _old = TextEditingController();
  final _new = TextEditingController();
  final _again = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _old.dispose();
    _new.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_new.text != _again.text) {
      setState(() => _error = 'New PINs do not match.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await SettingsService()
          .changeMyPin(user: widget.user, oldPin: _old.text, newPin: _new.text);
      if (mounted) Navigator.pop(context, true);
    } on SettingsException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _pinField(TextEditingController c, String label) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: c,
          obscureText: true,
          keyboardType: TextInputType.number,
          maxLength: 4,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(labelText: label, counterText: ''),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Change my PIN'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _pinField(_old, 'Current PIN'),
            _pinField(_new, 'New PIN (4 digits)'),
            _pinField(_again, 'New PIN again'),
            if (_error != null)
              Text(_error!,
                  style: TextStyle(color: Colors.red.shade400, fontSize: 15)),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
            onPressed: _saving ? null : _save, child: const Text('Save')),
      ],
    );
  }
}

/// Shows what the backup holds and asks for the Owner's PIN.
class _ConfirmRestoreDialog extends StatefulWidget {
  final BackupInfo info;

  const _ConfirmRestoreDialog({required this.info});

  @override
  State<_ConfirmRestoreDialog> createState() => _ConfirmRestoreDialogState();
}

class _ConfirmRestoreDialogState extends State<_ConfirmRestoreDialog> {
  final _pin = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final owner = await AuthService().authorizeOwner(_pin.text);
    if (!mounted) return;
    if (owner == null) {
      setState(() => _error = 'Wrong Owner PIN.');
      return;
    }
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final i = widget.info;
    final last = i.lastEntryAt;
    return AlertDialog(
      icon: const Icon(Icons.warning_amber_rounded,
          color: AppColors.udhaar, size: 44),
      title: const Text('Restore this backup?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            KeyValueRow('Shop', i.shopName),
            KeyValueRow('Customers', '${i.customers}'),
            KeyValueRow('Products', '${i.products}'),
            KeyValueRow('Entries', '${i.transactions}'),
            if (last != null) KeyValueRow('Last entry', last.split(' ').first),
            const SizedBox(height: 10),
            const Text(
                'ALL data now on this phone will be replaced by this backup.',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            TextField(
              controller: _pin,
              obscureText: true,
              autofocus: true,
              keyboardType: TextInputType.number,
              maxLength: 4,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                  labelText: 'Owner PIN (current)',
                  counterText: '',
                  errorText: _error),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel')),
        FilledButton(onPressed: _confirm, child: const Text('Restore')),
      ],
    );
  }
}
