import 'package:flutter/material.dart';

import 'package:asks/core/database/removal.dart';
import 'package:asks/core/widgets/record_actions.dart';
import 'package:asks/features/inventory/models/product_model.dart';
import 'package:asks/features/inventory/services/inventory_service.dart';

/// Remove a product. If stock is left, asks whether to set it to 0 first
/// (saved as a stock correction, so it shows in the history). True when
/// the product was removed.
Future<bool> removeProduct(BuildContext context, Product p) async {
  final service = InventoryService();
  if (!await confirmRemove(context, name: p.name, kind: 'product')) {
    return false;
  }
  Future<RemoveResult?> run({required bool clear}) async {
    try {
      return await service.deleteProduct(p.id, clearStock: clear);
    } on StockLeftException catch (e) {
      if (!context.mounted) return null;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.inventory_2_rounded, size: 34),
          title: const Text('Stock is left'),
          content: Text('${e.message}\n\nSet the stock to 0 (saved as a '
              'stock correction) and remove the product?'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            FilledButton(
              style:
                  FilledButton.styleFrom(backgroundColor: Colors.red.shade600),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('SET 0 & REMOVE'),
            ),
          ],
        ),
      );
      if (ok != true) return null;
      return run(clear: true);
    }
  }

  try {
    final r = await run(clear: false);
    if (r == null) return false;
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(r.message(p.name))));
    }
    return true;
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    }
    return false;
  }
}
