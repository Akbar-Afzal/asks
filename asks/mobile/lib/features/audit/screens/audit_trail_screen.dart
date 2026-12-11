// ASKS — Audit Trail (paper Step 12, Req. 24). Owner only: who changed
// what, when, and why, newest first. Read-only.

import 'package:flutter/material.dart';

import '../models/audit_entry.dart';
import '../services/audit_service.dart';

class AuditTrailScreen extends StatefulWidget {
  const AuditTrailScreen({super.key});

  @override
  State<AuditTrailScreen> createState() => _AuditTrailScreenState();
}

class _AuditTrailScreenState extends State<AuditTrailScreen> {
  List<AuditEntry> _entries = const [];
  String? _action; // null = all
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final entries = await AuditService().list(action: _action);
      if (!mounted) return;
      setState(() {
        _entries = entries;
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

  String _two(int n) => n.toString().padLeft(2, '0');

  String _when(DateTime t) => '${_two(t.day)}/${_two(t.month)}/${t.year}  '
      '${_two(t.hour)}:${_two(t.minute)}';

  Widget _chip(String? action, String label) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(label, style: const TextStyle(fontSize: 16)),
          selected: _action == action,
          onSelected: (_) {
            setState(() => _action = action);
            _load();
          },
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Audit Trail')),
      body: SafeArea(
        child: Column(
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Row(
                children: [
                  _chip(null, 'All'),
                  for (final e in AuditAction.labels.entries)
                    _chip(e.key, e.value),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        if (_error != null)
                          Text(_error!,
                              style: const TextStyle(
                                  color: Colors.red, fontSize: 16)),
                        if (_entries.isEmpty && _error == null)
                          const Text('Nothing recorded yet.',
                              style: TextStyle(fontSize: 17)),
                        for (final e in _entries)
                          Card(
                            child: ListTile(
                              title: Text(e.actionLabel,
                                  style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold)),
                              subtitle: Text(
                                '${_when(e.time)}  ·  ${e.userName ?? 'Unknown'}'
                                '${e.reason == null ? '' : '\n${e.reason}'}',
                                style: const TextStyle(fontSize: 16),
                              ),
                              isThreeLine: e.reason != null,
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
