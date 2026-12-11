import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:asks/core/utils/money.dart';
import 'package:asks/features/inventory/models/product_model.dart';
import 'package:asks/features/inventory/screens/add_product_screen.dart';
import 'package:asks/features/inventory/services/inventory_service.dart';
import 'package:asks/features/suppliers/models/purchase_model.dart';
import 'package:asks/features/suppliers/models/supplier_model.dart';
import 'package:asks/features/suppliers/models/supplier_payment.dart';
import 'package:asks/features/suppliers/services/supplier_service.dart';

/// New Purchase: stock bought from a supplier. Saving adds the quantities to
/// the products' stock; the part not paid now becomes the supplier's payable.
/// When [supplierId] is null the shopkeeper picks the supplier here.
class NewPurchaseScreen extends StatefulWidget {
  const NewPurchaseScreen({super.key, this.supplierId});

  final String? supplierId;

  @override
  State<NewPurchaseScreen> createState() => _NewPurchaseScreenState();
}

class _Line {
  String? productId;
  final qtyController = TextEditingController();
  final costController = TextEditingController();

  void dispose() {
    qtyController.dispose();
    costController.dispose();
  }
}

class _NewPurchaseScreenState extends State<NewPurchaseScreen> {
  final _supplierService = SupplierService();
  final _inventoryService = InventoryService();
  final _paidController = TextEditingController();

  List<Supplier> _suppliers = const [];
  List<Product> _products = const [];
  final List<_Line> _lines = [_Line()];
  String? _supplierId;
  String _method = 'cash';

  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _supplierId = widget.supplierId;
    _load();
  }

  @override
  void dispose() {
    _paidController.dispose();
    for (final l in _lines) {
      l.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final suppliers = await _supplierService.listSuppliers();
      final products = await _inventoryService.listProducts();
      if (!mounted) return;
      setState(() {
        _suppliers = suppliers;
        _products = products;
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

  /// Opens the existing Add Product screen, then reloads the product list
  /// and selects the new product on the first line that has none.
  Future<void> _newProduct() async {
    final before = _products.map((p) => p.id).toSet();
    final added = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => const AddProductScreen()),
    );
    if (added != true || !mounted) return;
    try {
      final products = await _inventoryService.listProducts();
      if (!mounted) return;
      setState(() {
        _products = products;
        final fresh = products.where((p) => !before.contains(p.id)).toList();
        if (fresh.isNotEmpty) {
          for (final l in _lines) {
            if (l.productId == null) {
              l.productId = fresh.first.id;
              break;
            }
          }
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    }
  }

  void _addLine() => setState(() => _lines.add(_Line()));

  void _removeLine(int index) {
    setState(() {
      final removed = _lines.removeAt(index);
      removed.dispose();
    });
  }

  double? _qtyOf(_Line l) {
    final v = double.tryParse(l.qtyController.text.trim());
    if (v == null || v <= 0) return null;
    return v;
  }

  int? _costOf(_Line l) {
    final v = parseRupeesToPaisa(l.costController.text);
    if (v == null || v <= 0) return null;
    return v;
  }

  int _lineTotal(_Line l) {
    final q = _qtyOf(l);
    final c = _costOf(l);
    if (q == null || c == null) return 0;
    return (q * c).round();
  }

  int get _total => _lines.fold<int>(0, (sum, l) => sum + _lineTotal(l));

  int get _paid => parseRupeesToPaisa(_paidController.text) ?? 0;

  Future<void> _save() async {
    final supplierId = _supplierId;
    if (supplierId == null) {
      setState(() => _error = 'Please choose a supplier.');
      return;
    }
    final inputs = <PurchaseLineInput>[];
    for (final l in _lines) {
      final productId = l.productId;
      final qty = _qtyOf(l);
      final cost = _costOf(l);
      if (productId == null || qty == null || cost == null) {
        setState(() =>
            _error = 'Every item needs a product, a quantity and a cost.');
        return;
      }
      inputs.add(PurchaseLineInput(
        productId: productId,
        quantity: qty,
        unitCostPaisa: cost,
      ));
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await _supplierService.addPurchase(
        supplierId: supplierId,
        lines: inputs,
        paidPaisa: _paid,
        method: _paid > 0 ? _method : null,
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

  Widget _lineCard(int index) {
    final l = _lines[index];
    final decimal = FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'));
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: DropdownButton<String>(
                    value: l.productId,
                    isExpanded: true,
                    hint: const Text('Choose product'),
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge!
                        .copyWith(fontSize: 20),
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
                    onChanged: (v) => setState(() => l.productId = v),
                  ),
                ),
                if (_lines.length > 1)
                  IconButton(
                    tooltip: 'Remove item',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _removeLine(index),
                  ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: l.qtyController,
                    style: const TextStyle(fontSize: 20),
                    decoration: const InputDecoration(labelText: 'Quantity'),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [decimal],
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: l.costController,
                    style: const TextStyle(fontSize: 20),
                    decoration:
                        const InputDecoration(labelText: 'Cost each (Rs.)'),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [decimal],
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Item total: ${formatRupees(_lineTotal(l))}',
                style: const TextStyle(fontSize: 16),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildForm() {
    final decimal = FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'));
    final total = _total;
    final paid = _paid;
    final due = total - paid;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (widget.supplierId == null) ...[
          const Text('Supplier', style: TextStyle(fontSize: 16)),
          DropdownButton<String>(
            value: _supplierId,
            isExpanded: true,
            hint: const Text('Choose supplier'),
            style:
                Theme.of(context).textTheme.titleLarge!.copyWith(fontSize: 20),
            items: [
              for (final s in _suppliers)
                DropdownMenuItem(value: s.id, child: Text(s.name)),
            ],
            onChanged: (v) => setState(() => _supplierId = v),
          ),
          if (_suppliers.isEmpty)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text('Add a supplier first (Payables tab).'),
            ),
          const SizedBox(height: 8),
        ] else
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              _suppliers
                  .where((s) => s.id == widget.supplierId)
                  .map((s) => s.name)
                  .join(),
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
          ),
        for (var i = 0; i < _lines.length; i++) _lineCard(i),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _addLine,
                child: const Text('+ Add item'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton(
                onPressed: _newProduct,
                child: const Text('+ New Product'),
              ),
            ),
          ],
        ),
        const Divider(height: 32),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('TOTAL',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            Text(formatRupees(total),
                style:
                    const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _paidController,
          style: const TextStyle(fontSize: 20),
          decoration: const InputDecoration(
            labelText: 'Paid now (Rs.)',
            helperText: 'Empty = nothing paid',
          ),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [decimal],
          onChanged: (_) => setState(() {}),
        ),
        if (paid > 0) ...[
          const SizedBox(height: 8),
          const Text('Paid by', style: TextStyle(fontSize: 16)),
          Wrap(
            spacing: 8,
            children: [
              for (final m in supplierPaymentMethods)
                ChoiceChip(
                  label: Text(supplierMethodLabel(m)),
                  selected: _method == m,
                  onSelected: (_) => setState(() => _method = m),
                ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Due (payable)', style: TextStyle(fontSize: 20)),
            Text(
              formatRupees(due < 0 ? 0 : due),
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: due > 0 ? Colors.red.shade700 : null,
              ),
            ),
          ],
        ),
        if (paid > total && total > 0)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Paid is more than the total. Use Paid on the supplier screen '
              'for an advance.',
              style: TextStyle(color: Colors.red),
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
              : const Text('Save Purchase'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      body = _buildForm();
    }
    return Scaffold(
      appBar: AppBar(title: const Text('New Purchase')),
      body: SafeArea(child: body),
    );
  }
}
