// ASKS — Settings > Shop profile (Owner): shop name, owner, phone, address
// and the language the app speaks / writes reminders in.

import 'package:flutter/material.dart';

import '../../auth/models/user_model.dart';
import '../services/settings_service.dart';

class ShopProfileScreen extends StatefulWidget {
  final UserModel owner;

  const ShopProfileScreen({super.key, required this.owner});

  @override
  State<ShopProfileScreen> createState() => _ShopProfileScreenState();
}

class _ShopProfileScreenState extends State<ShopProfileScreen> {
  final _service = SettingsService();
  final _name = TextEditingController();
  final _ownerName = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  String _language = 'en';
  String _oldName = '';
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _ownerName.dispose();
    _phone.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final s = await _service.loadShop();
      if (!mounted) return;
      setState(() {
        _name.text = s.name;
        _oldName = s.name;
        _ownerName.text = s.ownerName;
        _phone.text = s.phone;
        _address.text = s.address;
        _language = s.language;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _loading = false;
        });
      }
    }
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await _service.updateShop(
        by: widget.owner,
        name: _name.text,
        ownerName: _ownerName.text,
        phone: _phone.text,
        address: _address.text,
        language: _language,
      );
      if (mounted) Navigator.pop(context, true);
    } on SettingsException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not save: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final nameChanged =
        _name.text.trim().toLowerCase() != _oldName.trim().toLowerCase();
    return Scaffold(
      appBar: AppBar(title: const Text('Shop profile')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                TextField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: 'Shop name',
                    prefixIcon: const Icon(Icons.storefront_rounded),
                    helperText: nameChanged
                        ? 'Use this new name when you log in'
                        : 'Also used to log in',
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _ownerName,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                      labelText: 'Owner name',
                      prefixIcon: Icon(Icons.person_rounded)),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                      labelText: 'Phone',
                      prefixIcon: Icon(Icons.phone_rounded),
                      helperText: 'Needed for Forgot PIN'),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _address,
                  textCapitalization: TextCapitalization.sentences,
                  maxLines: 2,
                  decoration: const InputDecoration(
                      labelText: 'Address',
                      prefixIcon: Icon(Icons.location_on_rounded)),
                ),
                const SizedBox(height: 18),
                const Text('Language',
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                const Text(
                    'Used for spoken replies, Ask answers and reminder SMS.',
                    style: TextStyle(fontSize: 14)),
                const SizedBox(height: 8),
                RadioGroup<String>(
                  groupValue: _language,
                  onChanged: (v) => setState(() => _language = v ?? _language),
                  child: Column(
                    children: [
                      for (final e in SettingsService.languages.entries)
                        RadioListTile<String>(
                          contentPadding: EdgeInsets.zero,
                          value: e.key,
                          title: Text(e.value,
                              style: const TextStyle(fontSize: 17)),
                        ),
                    ],
                  ),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(_error!,
                        style: TextStyle(
                            color: Colors.red.shade400, fontSize: 15)),
                  ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 56,
                  child: FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: const Icon(Icons.save_rounded),
                    label: const Text('Save'),
                  ),
                ),
              ],
            ),
    );
  }
}
