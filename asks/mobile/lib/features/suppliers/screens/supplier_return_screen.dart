import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:asks/core/utils/money.dart';
import 'package:asks/features/inventory/models/product_model.dart';
import 'package:asks/features/inventory/services/inventory_service.dart';
import 'package:asks/features/suppliers/models/supplier_model.dart';
import 'package:asks/features/suppliers/services/supplier_service.dart';

/// Return: goods sent back to the supplier. Saving takes the quantity out of
/// stock and lowers the supplier's balance by the value of the goods.
class SupplierReturnScreen extends StatefulWidget {
  const SupplierReturnScreen({super.key, required this.supplier});

  final Supplier supplier;

  @override
  State<SupplierReturnScreen> createState() => _SupplierReturnScreenState();
}

class _SupplierReturnScreenState extends State<SupplierReturnScreen> {
  final _service = SupplierService();
  final _inventoryService = InventoryService();
  final _qtyController = TextEditingController();
  final _valueController = TextEditingController();
  final _noteController = TextEditingController();

  List<Product> _products = const [];
  String? _productId;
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
    _qtyController.dispose();
    _valueController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final products = await _inventoryService.listProducts();
      if (!mounted) return;
      setState(() {
        _products = products;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Product? get _product {
    for (final p in _products) {
      if (p.id == _productId) return p;
    }
    return null;
  }

  double? get _qty {
    final v = double.tryParse(_qtyController.text.trim());
    if (v == null || v <= 0) return null;
    return v;
  }

  int get _value => parseRupeesToPaisa(_valueController.text) ?? 0;

  int get _balanceAfter => widget.supplier.balancePaisa - _value;

  Future<void> _save() async {
    final product = _product;
    final qty = _qty;
    final value = parseRupeesToPaisa(_valueController.text);
    if (product == null) {
      setState(() => _error = 'Please choose a product.');
      return;
    }
    if (qty == null) {
      setState(() => _error = 'Please enter a quantity above zero.');
      return;
    }
    if (qty > product.stockQuantity) {
      setState(() =>
          _error = 'Only ${formatQty(product.stockQuantity)} ${product.unit} '
              'in stock.');
      return;
    }
    if (value == null || value <= 0) {
      setState(() => _error = 'Please enter the value of the goods.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await _service.recordReturn(
        supplierId: widget.supplier.id,
        productId: product.id,
        quantity: qty,
        valuePaisa: value,
        note: _noteController.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on SupplierException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not save: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.supplier;
    final product = _product;

    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      body = ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            s.name,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            'Balance: ${supplierBalanceText(s.balancePaisa)}',
            style: TextStyle(
              fontSize: 18,
              color: supplierBalanceColor(s.balancePaisa),
            ),
          ),
          const SizedBox(height: 16),
          const Text('Product', style: TextStyle(fontSize: 16)),
          DropdownButton<String>(
            value: _productId,
            isExpanded: true,
            hint: const Text('Choose product'),
            style:
                Theme.of(context).textTheme.titleLarge!.copyWith(fontSize: 20),
            items: [
              for (final p in _products)
                DropdownMenuItem(
                  value: p.id,
                  child: Text(
                    '${p.name} (${formatQty(p.stockQuantity)} ${p.unit})',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (v) => setState(() => _productId = v),
          ),
          if (product != null)
            Text(
                'In stock: ${formatQty(product.stockQuantity)} ${product.unit}'),
          const SizedBox(height: 8),
          TextField(
            controller: _qtyController,
            style: const TextStyle(fontSize: 22),
            decoration: InputDecoration(
              labelText: product == null
                  ? 'Quantity returned'
                  : 'Quantity returned (${product.unit})',
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _valueController,
            style: const TextStyle(fontSize: 22),
            decoration: const InputDecoration(
              labelText: 'Value of the goods (Rs.)',
              helperText: 'The amount the supplier credits you',
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
            ],
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _noteController,
            style: const TextStyle(fontSize: 20),
            decoration: const InputDecoration(labelText: 'Note (optional)'),
          ),
          if (_value > 0)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                'After this: ${supplierBalanceText(_balanceAfter)}',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: supplierBalanceColor(_balanceAfter),
                ),
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                _error!,
                style: const TextStyle(color: Colors.red, fontSize: 16),
              ),
            ),
          const SizedBox(height: 24),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(64),
            ),
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 3),
                  )
                : const Text('Save Return'),
          ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Return to Supplier')),
      body: SafeArea(child: body),
    );
  }
}
