// ASKS — Staff screen (paper Step 12, section 8 roles). Owner only: add a
// Shopkeeper or Staff member with their own PIN, tick what they may open,
// switch them off, or give a new PIN.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/widgets/big_button.dart';
import '../../auth/models/permissions.dart';
import '../../auth/models/user_model.dart';
import '../services/staff_service.dart';

class StaffScreen extends StatefulWidget {
  const StaffScreen({super.key, required this.owner});

  final UserModel owner;

  @override
  State<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends State<StaffScreen> {
  List<UserModel> _people = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final people = await StaffService().list(widget.owner.shopId);
      if (!mounted) return;
      setState(() {
        _people = people;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _open(UserModel? person) async {
    final changed = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => PersonScreen(owner: widget.owner, person: person),
    ));
    if (changed == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Staff')),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_error != null)
                    Text(_error!,
                        style:
                            const TextStyle(color: Colors.red, fontSize: 16)),
                  for (final p in _people)
                    Card(
                      child: ListTile(
                        leading: Icon(
                          p.isOwner ? Icons.star : Icons.person,
                          color: p.active ? null : Colors.grey,
                        ),
                        title: Text(p.name,
                            style: TextStyle(
                                fontSize: 20,
                                color: p.active ? null : Colors.grey)),
                        subtitle: Text(
                          p.isOwner
                              ? 'Owner: everything'
                              : p.active
                                  ? p.roleLabel
                                  : '${p.roleLabel}  (switched off)',
                          style: const TextStyle(fontSize: 16),
                        ),
                        trailing:
                            p.isOwner ? null : const Icon(Icons.chevron_right),
                        onTap: p.isOwner ? null : () => _open(p),
                      ),
                    ),
                  const SizedBox(height: 16),
                  BigButton(label: 'Add Person', onPressed: () => _open(null)),
                ],
              ),
      ),
    );
  }
}

/// Add a person ([person] null) or change one.
class PersonScreen extends StatefulWidget {
  const PersonScreen({super.key, required this.owner, this.person});

  final UserModel owner;
  final UserModel? person;

  @override
  State<PersonScreen> createState() => _PersonScreenState();
}

class _PersonScreenState extends State<PersonScreen> {
  final _service = StaffService();
  final _name = TextEditingController();
  final _pin = TextEditingController();
  late String _role;
  late Set<String> _permissions;
  bool _saving = false;
  String? _error;

  bool get _isNew => widget.person == null;

  @override
  void initState() {
    super.initState();
    final p = widget.person;
    _role = p?.role ?? 'staff';
    _permissions = {...(p?.permissions ?? Permission.defaultsFor(_role))};
  }

  @override
  void dispose() {
    _name.dispose();
    _pin.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await action();
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _save() => _run(() async {
        if (_isNew) {
          await _service.add(
            by: widget.owner,
            name: _name.text,
            role: _role,
            pin: _pin.text,
            permissions: _permissions,
          );
        } else {
          await _service.setPermissions(
            by: widget.owner,
            userId: widget.person!.userId,
            permissions: _permissions,
          );
        }
      });

  /// Asks for a new 4-digit PIN.
  Future<String?> _askPin(String title) {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c,
          autofocus: true,
          obscureText: true,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(4),
          ],
          style: const TextStyle(fontSize: 22),
          decoration: const InputDecoration(labelText: 'New PIN'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(c.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _resetPin() async {
    final pin = await _askPin('New PIN for ${widget.person!.name}');
    if (pin == null) return;
    await _run(() => _service.resetPin(
        by: widget.owner, userId: widget.person!.userId, pin: pin));
  }

  Future<void> _switch() async {
    final p = widget.person!;
    if (p.active) {
      await _run(() => _service.switchOff(by: widget.owner, userId: p.userId));
      return;
    }
    final pin = await _askPin('Switch on ${p.name}: new PIN');
    if (pin == null) return;
    await _run(
        () => _service.switchOn(by: widget.owner, userId: p.userId, pin: pin));
  }

  Widget _outlined(String label, VoidCallback onPressed) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: OutlinedButton(
          onPressed: _saving ? null : onPressed,
          style:
              OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
          child: Text(label, style: const TextStyle(fontSize: 18)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = widget.person;
    return Scaffold(
      appBar: AppBar(title: Text(p == null ? 'Add Person' : p.name)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
          children: [
            if (p == null) ...[
              TextField(
                controller: _name,
                style: const TextStyle(fontSize: 20),
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                children: [
                  for (final r in const ['shopkeeper', 'staff'])
                    ChoiceChip(
                      label: Text(Permission.roleLabels[r]!,
                          style: const TextStyle(fontSize: 18)),
                      selected: _role == r,
                      onSelected: (_) => setState(() {
                        _role = r;
                        _permissions = Permission.defaultsFor(r);
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _pin,
                obscureText: true,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(4),
                ],
                style: const TextStyle(fontSize: 22),
                decoration: const InputDecoration(
                  labelText: 'PIN (4 digits)',
                  helperText: 'Their own PIN for the Login screen',
                ),
              ),
            ] else
              Text(
                p.active ? p.roleLabel : '${p.roleLabel}  (switched off)',
                style: const TextStyle(fontSize: 18),
              ),
            const SizedBox(height: 16),
            const Text('May open',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            for (final e in Permission.labels.entries)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(e.value, style: const TextStyle(fontSize: 17)),
                value: _permissions.contains(e.key),
                onChanged: (v) => setState(() {
                  if (v == true) {
                    _permissions.add(e.key);
                  } else {
                    _permissions.remove(e.key);
                  }
                }),
              ),
            const Text(
              'Owner only: staff, financial view, audit, reopen, reverse.',
              style: TextStyle(fontSize: 13, color: Colors.black54),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_error!,
                    style: const TextStyle(color: Colors.red, fontSize: 16)),
              ),
            const SizedBox(height: 16),
            BigButton(
                label: p == null ? 'Add' : 'Save',
                loading: _saving,
                onPressed: _save),
            if (p != null) ...[
              _outlined('New PIN', _resetPin),
              _outlined(p.active ? 'Switch Off' : 'Switch On', _switch),
            ],
          ],
        ),
      ),
    );
  }
}
