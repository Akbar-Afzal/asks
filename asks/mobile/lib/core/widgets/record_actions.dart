// ASKS — Shared edit / remove / restore pieces for Customers, Inventory and
// Suppliers: the "Remove?" confirmation, the "⋮" menu, and the Archived
// list where removed-with-history records can be restored.

import 'package:flutter/material.dart';

import 'package:asks/core/database/removal.dart';
import 'package:asks/core/theme/app_theme.dart';
import 'package:asks/core/widgets/ui_kit.dart';

/// "Remove Aslam?" — explains delete vs archive. True when confirmed.
Future<bool> confirmRemove(BuildContext context,
    {required String name, required String kind}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: Icon(Icons.delete_outline_rounded,
          color: Colors.red.shade600, size: 36),
      title: Text('Remove $name?'),
      content: Text(
        'If this $kind has no history it is deleted for good.\n\n'
        'If it has history (sales, payments, stock), it is archived: '
        'hidden from lists, history and reports kept, and you can '
        'restore it from Archived.',
        style: const TextStyle(fontSize: 15.5),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel')),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: Colors.red.shade600),
          onPressed: () => Navigator.pop(ctx, true),
          icon: const Icon(Icons.delete_rounded),
          label: const Text('REMOVE'),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Runs [remove] after confirmation and shows what happened. True when
/// the record was removed.
Future<bool> removeWithConfirm(
  BuildContext context, {
  required String name,
  required String kind,
  required Future<RemoveResult> Function() remove,
}) async {
  if (!await confirmRemove(context, name: name, kind: kind)) return false;
  try {
    final r = await remove();
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(r.message(name))));
    }
    return true;
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          duration: const Duration(seconds: 5), content: Text(e.toString())));
    }
    return false;
  }
}

/// Actions of the "⋮" menu on a card.
enum RecordAction { edit, limit, stock, remove }

/// "⋮" menu with Edit / (extra) / Remove.
class RecordMenu extends StatelessWidget {
  const RecordMenu({
    super.key,
    required this.onSelected,
    this.extra = const {},
    this.canRemove = true,
  });

  final ValueChanged<RecordAction> onSelected;

  /// Extra items between Edit and Remove: action -> (label, icon).
  final Map<RecordAction, (String, IconData)> extra;
  final bool canRemove;

  @override
  Widget build(BuildContext context) {
    PopupMenuItem<RecordAction> item(
            RecordAction a, String label, IconData icon, Color color) =>
        PopupMenuItem(
          value: a,
          child: Row(children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(width: 12),
            Text(label,
                style:
                    TextStyle(color: color == AppColors.muted ? null : color)),
          ]),
        );
    return PopupMenuButton<RecordAction>(
      tooltip: 'More',
      icon: Icon(Icons.more_vert_rounded, color: AppColors.muted),
      onSelected: onSelected,
      itemBuilder: (_) => [
        item(RecordAction.edit, 'Edit', Icons.edit_rounded, AppColors.muted),
        for (final e in extra.entries)
          item(e.key, e.value.$1, e.value.$2, AppColors.muted),
        if (canRemove)
          item(RecordAction.remove, 'Remove', Icons.delete_outline_rounded,
              Colors.red.shade600),
      ],
    );
  }
}

/// Archived customers / products / suppliers with a Restore button each.
class ArchivedListScreen<T> extends StatefulWidget {
  const ArchivedListScreen({
    super.key,
    required this.title,
    required this.load,
    required this.name,
    required this.restore,
    this.subtitle,
    this.icon = Icons.inventory_2_outlined,
  });

  final String title;
  final Future<List<T>> Function() load;
  final String Function(T) name;
  final String Function(T)? subtitle;
  final Future<void> Function(T) restore;
  final IconData icon;

  @override
  State<ArchivedListScreen<T>> createState() => _ArchivedListScreenState<T>();
}

class _ArchivedListScreenState<T> extends State<ArchivedListScreen<T>> {
  List<T>? _items;
  String? _error;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final items = await widget.load();
      if (mounted) setState(() => _items = items);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _restore(T item) async {
    try {
      await widget.restore(item);
      _changed = true;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${widget.name(item)} restored')));
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: _error != null
            ? EmptyState(_error!, icon: Icons.error_outline)
            : items == null
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    padding: const EdgeInsets.only(top: 12, bottom: 24),
                    children: [
                      Padding(
                        padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                        child: Text(
                            'Removed but kept for their history. Restore to '
                            'use them again.',
                            style: TextStyle(color: AppColors.muted)),
                      ),
                      if (items.isEmpty)
                        EmptyState('Nothing archived.', icon: widget.icon)
                      else
                        for (final i in items)
                          StripeCard(
                            color: Colors.grey,
                            child: Row(children: [
                              IconCircle(
                                  icon: Icons.archive_rounded,
                                  color: Colors.grey.shade600,
                                  size: 40),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(widget.name(i),
                                        style: const TextStyle(
                                            fontSize: 16.5,
                                            fontWeight: FontWeight.w700)),
                                    if (widget.subtitle != null)
                                      Text(widget.subtitle!(i),
                                          style: TextStyle(
                                              fontSize: 13,
                                              color: AppColors.muted)),
                                  ],
                                ),
                              ),
                              FilledButton.tonalIcon(
                                onPressed: () => _restore(i),
                                icon: const Icon(Icons.unarchive_rounded),
                                label: const Text('Restore',
                                    style: TextStyle(fontSize: 15)),
                              ),
                            ]),
                          ),
                    ],
                  ),
      ),
    );
  }
}
