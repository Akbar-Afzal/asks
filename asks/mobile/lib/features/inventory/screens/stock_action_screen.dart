import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:asks/core/theme/app_theme.dart';
import 'package:asks/core/utils/money.dart';
import 'package:asks/core/widgets/big_button.dart';
import 'package:asks/core/widgets/ui_kit.dart';
import 'package:asks/features/inventory/models/product_model.dart';
import 'package:asks/features/inventory/screens/stock_history_screen.dart';
import 'package:asks/features/inventory/screens/stock_widgets.dart';
import 'package:asks/features/inventory/services/inventory_service.dart';

enum _StockAction { stockIn, damaged, expired, correction }

/// Change the stock of one product (paper Step 5A): stock in, damaged,
/// expired, or a correction to the counted quantity. Every change is saved
/// in stock_adjustment.
class StockActionScreen extends StatefulWidget {
  const StockActionScreen({super.key, required this.product});

  final Product product;

  @override
  State<StockActionScreen> createState() => _StockActionScreenState();
}

class _StockActionScreenState extends State<StockActionScreen> {
  static const _fieldStyle = TextStyle(fontSize: 19);

  final _service = InventoryService();
  final _qtyController = TextEditingController();
  final _noteController = TextEditingController();

  _StockAction _action = _StockAction.stockIn;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _qtyController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  String _label(_StockAction a) {
    switch (a) {
      case _StockAction.stockIn:
        return 'Stock In';
      case _StockAction.damaged:
        return 'Damaged';
      case _StockAction.expired:
        return 'Expired';
      case _StockAction.correction:
        return 'Correction';
    }
  }

  double? get _qty => double.tryParse(_qtyController.text.trim());

  bool get _needsReason =>
      _action == _StockAction.damaged || _action == _StockAction.expired;

  /// Quick picks for the reason; the shopkeeper can also type one.
  List<String> get _quickReasons => switch (_action) {
        _StockAction.damaged => const [
            'Broken',
            'Leaked',
            'Wet',
            'Torn packet',
            'Rats / insects',
          ],
        _StockAction.expired => const [
            'Past expiry date',
            'Spoiled',
            'Bad smell',
            'Changed colour',
          ],
        _ => const <String>[],
      };

  bool get _canSave {
    final q = _qty;
    if (_saving || q == null) return false;
    if (_needsReason && _noteController.text.trim().isEmpty) return false;
    return _action == _StockAction.correction ? q >= 0 : q > 0;
  }

  String _actionKey(_StockAction a) => switch (a) {
        _StockAction.stockIn => 'stock_in',
        _StockAction.damaged => 'damaged',
        _StockAction.expired => 'expired',
        _StockAction.correction => 'correction',
      };

  Future<void> _save() async {
    final qty = _qty;
    if (qty == null) return;
    final id = widget.product.id;
    final note = _noteController.text;

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      switch (_action) {
        case _StockAction.stockIn:
          await _service.stockIn(productId: id, quantity: qty, note: note);
          break;
        case _StockAction.damaged:
          await _service.reduceStock(
            productId: id,
            quantity: qty,
            reason: 'damaged',
            note: note,
          );
          break;
        case _StockAction.expired:
          await _service.reduceStock(
            productId: id,
            quantity: qty,
            reason: 'expired',
            note: note,
          );
          break;
        case _StockAction.correction:
          await _service.correctStock(
            productId: id,
            actualQuantity: qty,
            note: note,
          );
          break;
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

  Future<void> _openHistory() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => StockHistoryScreen(product: widget.product),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final qtyLabel = _action == _StockAction.correction
        ? 'Actual stock (${p.unit})'
        : 'Quantity (${p.unit})';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Stock'),
        actions: [
          IconButton(
            tooltip: 'History',
            icon: const Icon(Icons.history_rounded),
            onPressed: _openHistory,
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 16),
          children: [
            HeroCard(
              label: p.name,
              value: 'Current stock: ${formatQty(p.stockQuantity)} ${p.unit}',
              stats: [
                HeroStat('Price', '${formatRupees(p.pricePaisa)}/${p.unit}',
                    Icons.sell_rounded),
                HeroStat(
                    'Low limit',
                    p.lowStockLimit > 0
                        ? '${formatQty(p.lowStockLimit)} ${p.unit}'
                        : 'Not set',
                    Icons.warning_amber_rounded),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final a in _StockAction.values)
                        ChoiceChip(
                          avatar: Icon(movementLook(_actionKey(a)).icon,
                              size: 18,
                              color: _action == a
                                  ? movementLook(_actionKey(a)).text
                                  : AppColors.muted),
                          label: Text(_label(a)),
                          selected: _action == a,
                          selectedColor: movementLook(_actionKey(a))
                              .color
                              .withValues(alpha: 0.2),
                          onSelected: (_) => setState(() {
                            _action = a;
                            _noteController.clear();
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _qtyController,
                    style: _fieldStyle,
                    autofocus: true,
                    decoration: InputDecoration(
                        labelText: qtyLabel,
                        prefixIcon: const Icon(Icons.scale_rounded)),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                    ],
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _noteController,
                    style: _fieldStyle,
                    decoration: InputDecoration(
                      labelText: _needsReason
                          ? (_action == _StockAction.damaged
                              ? 'Reason for damage'
                              : 'Reason for expiry')
                          : 'Note (optional)',
                      prefixIcon: Icon(_needsReason
                          ? Icons.help_outline_rounded
                          : Icons.edit_note_rounded),
                      helperText: _needsReason ? 'Required' : null,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  if (_quickReasons.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final r in _quickReasons)
                        ActionChip(
                          label: Text(r),
                          onPressed: () => setState(() {
                            _noteController.text = r;
                          }),
                        ),
                    ]),
                  ],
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
                    label: 'Save',
                    loading: _saving,
                    onPressed: _canSave ? _save : null,
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _openHistory,
                    icon: const Icon(Icons.history_rounded),
                    style: const ButtonStyle(
                      minimumSize: WidgetStatePropertyAll(Size.fromHeight(60)),
                    ),
                    label: const Text('History'),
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
