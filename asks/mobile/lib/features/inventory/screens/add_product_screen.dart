import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:asks/core/utils/money.dart';
import 'package:asks/core/widgets/big_button.dart';
import 'package:asks/features/inventory/models/product_model.dart';
import 'package:asks/features/inventory/screens/product_removal.dart';
import 'package:asks/features/inventory/services/inventory_service.dart';

/// Add Product (paper Step 5A). When [product] is given the same form edits
/// that product. Stock is not edited here: use the Stock tab so every change
/// is recorded.
class AddProductScreen extends StatefulWidget {
  const AddProductScreen({super.key, this.product});

  final Product? product;

  @override
  State<AddProductScreen> createState() => _AddProductScreenState();
}

class _AddProductScreenState extends State<AddProductScreen> {
  static const _units = ['kg', 'bottle', 'pack', 'piece'];
  static const _fieldStyle = TextStyle(fontSize: 20);

  final _service = InventoryService();
  final _nameController = TextEditingController();
  final _priceController = TextEditingController();
  final _lowController = TextEditingController();
  final _openingController = TextEditingController();
  late String _unit;

  bool _saving = false;
  String? _error;

  bool get _isEdit => widget.product != null;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    if (p == null) {
      _unit = _units.first;
    } else {
      _nameController.text = p.name;
      _priceController.text = _rupeesText(p.pricePaisa);
      _lowController.text =
          p.lowStockLimit > 0 ? formatQty(p.lowStockLimit) : '';
      _unit = p.unit;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    _lowController.dispose();
    _openingController.dispose();
    super.dispose();
  }

  String _rupeesText(int paisa) {
    if (paisa % 100 == 0) return (paisa ~/ 100).toString();
    return (paisa / 100).toStringAsFixed(2);
  }

  List<String> get _unitOptions =>
      _units.contains(_unit) ? _units : [..._units, _unit];

  /// Empty text counts as 0; invalid text gives null.
  double? _parseQty(String text) {
    final t = text.trim();
    if (t.isEmpty) return 0;
    final v = double.tryParse(t);
    if (v == null || v < 0) return null;
    return v;
  }

  Future<void> _save() async {
    final pricePaisa = parseRupeesToPaisa(_priceController.text);
    if (pricePaisa == null || pricePaisa <= 0) {
      setState(() => _error = 'Please enter a valid price.');
      return;
    }
    final low = _parseQty(_lowController.text);
    final opening = _parseQty(_openingController.text);
    if (low == null || opening == null) {
      setState(() => _error = 'Please enter valid quantities.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final p = widget.product;
      if (p == null) {
        await _service.addProduct(
          name: _nameController.text,
          unit: _unit,
          pricePaisa: pricePaisa,
          lowStockLimit: low,
          openingStock: opening,
        );
      } else {
        await _service.updateProduct(
          productId: p.id,
          name: _nameController.text,
          unit: _unit,
          pricePaisa: pricePaisa,
          lowStockLimit: low,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on InventoryException catch (e) {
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
    const qtyFormatter = _QtyFormatterHolder.formatter;
    final amountFormatter =
        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'));

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Edit Product' : 'Add Product'),
        actions: [
          if (_isEdit)
            IconButton(
              tooltip: 'Remove product',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () async {
                if (await removeProduct(context, widget.product!) &&
                    context.mounted) {
                  Navigator.of(context).pop(true);
                }
              },
            ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              controller: _nameController,
              style: _fieldStyle,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Product name'),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 16),
            const Text('Unit', style: TextStyle(fontSize: 16)),
            DropdownButton<String>(
              value: _unit,
              isExpanded: true,
              style: Theme.of(context)
                  .textTheme
                  .titleLarge!
                  .copyWith(fontSize: 20),
              items: [
                for (final u in _unitOptions)
                  DropdownMenuItem(value: u, child: Text(u)),
              ],
              onChanged: (v) => setState(() => _unit = v ?? _unit),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _priceController,
              style: _fieldStyle,
              decoration:
                  const InputDecoration(labelText: 'Price per unit (Rs.)'),
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [amountFormatter],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _lowController,
              style: _fieldStyle,
              decoration: const InputDecoration(
                labelText: 'Low-stock limit',
                helperText: 'Empty = no low-stock warning',
              ),
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: const [qtyFormatter],
            ),
            if (!_isEdit) ...[
              const SizedBox(height: 16),
              TextField(
                controller: _openingController,
                style: _fieldStyle,
                decoration: const InputDecoration(
                  labelText: 'Stock now',
                  helperText: 'Empty = 0',
                ),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: const [qtyFormatter],
              ),
            ] else
              const Padding(
                padding: EdgeInsets.only(top: 16),
                child: Text('To change stock, use the Stock tab.'),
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
            BigButton(
              label: 'Save Product',
              loading: _saving,
              onPressed: _saving ? null : _save,
            ),
          ],
        ),
      ),
    );
  }
}

/// Digits and one dot only, for quantities.
class _QtyFormatterHolder {
  static const formatter = _DigitsAndDot();
}

class _DigitsAndDot extends TextInputFormatter {
  const _DigitsAndDot();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final ok = RegExp(r'^[0-9]*\.?[0-9]*$').hasMatch(newValue.text);
    return ok ? newValue : oldValue;
  }
}
