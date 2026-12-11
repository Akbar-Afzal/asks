// ASKS — New Sale screen (Step 3: manual transaction entry)
// Paper Screen 3: customer, items with prices, TOTAL, payment split
// (Cash / Easypaisa / JazzCash / Bank / Udhaar) aur "Remaining" jo save
// se pehle 0 hona chahiye. Sab data local SQLite mein jata hai.
// Step 9: Udhaar par credit check (warning / block); block par Owner /
// Shopkeeper PIN se override.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/big_button.dart';
import '../../customers/models/credit_check.dart';
import '../../customers/models/customer_model.dart';
import '../../customers/screens/credit_widgets.dart';
import '../../customers/services/customer_service.dart';
import '../../inventory/models/product_model.dart' show formatQty;
import '../models/sale_draft.dart';
import '../models/sale_item_input.dart';
import '../services/sale_service.dart';

class NewSaleScreen extends StatefulWidget {
  final String shopId;
  final String userId;

  /// Customer screen se aane par naam bhara hota hai aur badla nahi ja
  /// sakta; Dashboard se aane par null (khali).
  final String? customerName;

  /// Voice / photo entry (Step 7): fields filled in, all still editable.
  final SaleDraft? draft;

  const NewSaleScreen({
    super.key,
    required this.shopId,
    required this.userId,
    this.customerName,
    this.draft,
  });

  @override
  State<NewSaleScreen> createState() => _NewSaleScreenState();
}

/// Ek item ki line: naam, miqdar, unit, qeemat (har ek ki).
class _ItemRow {
  final name = TextEditingController();
  final quantity = TextEditingController();
  final price = TextEditingController();
  String unit = 'kg';

  _ItemRow();

  _ItemRow.from(SaleDraftItem item) {
    name.text = item.name;
    quantity.text = formatQty(item.quantity);
    if (item.unitPricePaisa != null) {
      price.text = _rupeesText(item.unitPricePaisa!);
    }
    unit = item.unit;
  }

  bool get isEmpty =>
      name.text.trim().isEmpty &&
      quantity.text.trim().isEmpty &&
      price.text.trim().isEmpty;

  double? get qty {
    final v = double.tryParse(quantity.text.trim());
    return (v != null && v > 0) ? v : null;
  }

  int? get pricePaisa {
    final v = parseRupeesToPaisa(price.text);
    return (v != null && v > 0) ? v : null;
  }

  bool get isValid =>
      name.text.trim().isNotEmpty && qty != null && pricePaisa != null;

  int get lineTotal => isValid ? (qty! * pricePaisa!).round() : 0;

  void dispose() {
    name.dispose();
    quantity.dispose();
    price.dispose();
  }
}

class _NewSaleScreenState extends State<NewSaleScreen> {
  static const _methodLabels = {
    'cash': 'Cash',
    'easypaisa': 'Easypaisa',
    'jazzcash': 'JazzCash',
    'bank': 'Bank Transfer',
    'udhaar': 'Udhaar',
  };
  static const _units = ['kg', 'bottle', 'pack', 'piece'];
  static const _fieldStyle = TextStyle(fontSize: 20);

  final _saleService = SaleService();
  late final _customerController = TextEditingController(
      text: widget.customerName ?? widget.draft?.customerName ?? '');
  late final List<_ItemRow> _rows = [
    for (final item in widget.draft?.items ?? const <SaleDraftItem>[])
      _ItemRow.from(item)..unit = _units.contains(item.unit) ? item.unit : 'kg',
  ];
  late final Map<String, TextEditingController> _paymentControllers = {
    for (final m in _methodLabels.keys)
      m: TextEditingController(
        text: widget.draft?.payments[m] == null
            ? ''
            : _rupeesText(widget.draft!.payments[m]!),
      ),
  };
  final _amountFormatter =
      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'));

  bool _isSaving = false;
  String? _errorMessage;

  /// Khata customers by lower-case name, for the live credit check.
  Map<String, Customer> _customers = const {};

  @override
  void initState() {
    super.initState();
    if (_rows.isEmpty) _rows.add(_ItemRow());
    _loadCustomers();
  }

  Future<void> _loadCustomers() async {
    try {
      final list = await CustomerService().listCustomers();
      if (!mounted) return;
      setState(() => _customers = {
            for (final c in list) c.name.toLowerCase(): c,
          });
    } catch (_) {
      // The check on screen is a help; SaleService checks again on save.
    }
  }

  @override
  void dispose() {
    _customerController.dispose();
    for (final r in _rows) {
      r.dispose();
    }
    for (final c in _paymentControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  // ---- hisaab (har keystroke par dobara nikalta hai) ----
  int get _total => _rows.fold<int>(0, (sum, r) => sum + r.lineTotal);

  int _paymentOf(String method) =>
      parseRupeesToPaisa(_paymentControllers[method]!.text) ?? 0;

  int get _paid =>
      _methodLabels.keys.fold<int>(0, (sum, m) => sum + _paymentOf(m));

  int get _remaining => _total - _paid;

  bool get _hasInvalidRow => _rows.any((r) => !r.isEmpty && !r.isValid);

  bool get _hasInvalidPayment => _paymentControllers.values.any(
      (c) => c.text.trim().isNotEmpty && parseRupeesToPaisa(c.text) == null);

  bool get _needsCustomer =>
      _paymentOf('udhaar') > 0 && _customerController.text.trim().isEmpty;

  /// Step 9: credit check for the Udhaar part, null when there is none.
  CreditCheck? get _credit {
    final udhaar = _paymentOf('udhaar');
    final name = _customerController.text.trim();
    if (udhaar <= 0 || name.isEmpty) return null;
    final c = _customers[name.toLowerCase()];
    return CreditCheck(
      customerName: c?.name ?? name,
      knownCustomer: c != null,
      balancePaisa: c?.balancePaisa ?? 0,
      limitPaisa: c?.creditLimitPaisa ?? 0,
      newUdhaarPaisa: udhaar,
    );
  }

  bool get _formReady =>
      !_isSaving &&
      _total > 0 &&
      _remaining == 0 &&
      !_hasInvalidRow &&
      !_hasInvalidPayment &&
      !_needsCustomer;

  bool get _canSave => _formReady && !(_credit?.isBlocked ?? false);

  void _refresh() => setState(() {});

  void _removeRow(int index) {
    final removed = _rows[index];
    setState(() => _rows.removeAt(index));
    // Controller ko widget hatne ke baad dispose karte hain.
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  Future<void> _overrideAndSave(CreditCheck check) async {
    final override = await showCreditOverrideDialog(context, check);
    if (override == null || !mounted) return;
    await _save(creditOverride: override);
  }

  Future<void> _save({CreditOverride? creditOverride}) async {
    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      final items = [
        for (final r in _rows)
          if (!r.isEmpty)
            SaleItemInput(
              name: r.name.text.trim(),
              quantity: r.qty!,
              unit: r.unit,
              unitPricePaisa: r.pricePaisa!,
            ),
      ];
      final payments = {
        for (final m in _methodLabels.keys)
          if (_paymentOf(m) > 0) m: _paymentOf(m),
      };

      await _saleService.saveSale(
        shopId: widget.shopId,
        userId: widget.userId,
        customerName: _customerController.text,
        items: items,
        payments: payments,
        creditOverride: creditOverride,
      );

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on CreditBlockedException catch (e) {
      // The balance changed since the screen opened: show the new check.
      if (!mounted) return;
      setState(() => _errorMessage = e.check.explanation);
      await _loadCustomers();
    } on ArgumentError catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message.toString());
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = 'Could not save: $e');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Widget _buildRow(int index) {
    final row = _rows[index];
    return Card(
      key: ObjectKey(row),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            TextField(
              controller: row.name,
              style: _fieldStyle,
              decoration: const InputDecoration(labelText: 'Item'),
              textInputAction: TextInputAction.next,
              onChanged: (_) => _refresh(),
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: row.quantity,
                    style: _fieldStyle,
                    decoration: const InputDecoration(labelText: 'Qty'),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [_amountFormatter],
                    onChanged: (_) => _refresh(),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 3,
                  child: DropdownButton<String>(
                    value: row.unit,
                    isExpanded: true,
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge!
                        .copyWith(fontSize: 20),
                    items: [
                      for (final u in _units)
                        DropdownMenuItem(value: u, child: Text(u)),
                    ],
                    onChanged: (v) => setState(() => row.unit = v ?? row.unit),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: row.price,
                    style: _fieldStyle,
                    decoration: const InputDecoration(labelText: 'Price each'),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [_amountFormatter],
                    onChanged: (_) => _refresh(),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '= ${formatRupees(row.lineTotal)}',
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.bold),
                ),
                if (_rows.length > 1)
                  IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _removeRow(index),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final remainingColor =
        _remaining == 0 ? Colors.green.shade700 : Colors.red.shade700;
    final credit = _credit;

    return Scaffold(
      appBar: AppBar(title: const Text('New Sale')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              controller: _customerController,
              readOnly: widget.customerName != null,
              style: _fieldStyle,
              decoration: const InputDecoration(
                labelText: 'Customer',
                helperText: 'Needed for Udhaar',
              ),
              textInputAction: TextInputAction.next,
              onChanged: (_) => _refresh(),
            ),
            const SizedBox(height: 16),
            for (var i = 0; i < _rows.length; i++) _buildRow(i),
            OutlinedButton.icon(
              onPressed: () => setState(() => _rows.add(_ItemRow())),
              icon: const Icon(Icons.add),
              label: const Text('Add item', style: TextStyle(fontSize: 18)),
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
            ),
            const Divider(height: 32),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('TOTAL',
                    style:
                        TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                Text(formatRupees(_total),
                    style: const TextStyle(
                        fontSize: 22, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 16),
            const Text('Payment Split', style: TextStyle(fontSize: 18)),
            for (final entry in _methodLabels.entries)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: TextField(
                  controller: _paymentControllers[entry.key],
                  style: _fieldStyle,
                  decoration: InputDecoration(
                    labelText: entry.value,
                    errorText: (_paymentControllers[entry.key]!
                                .text
                                .trim()
                                .isNotEmpty &&
                            parseRupeesToPaisa(
                                    _paymentControllers[entry.key]!.text) ==
                                null)
                        ? 'Invalid amount'
                        : null,
                  ),
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [_amountFormatter],
                  onChanged: (_) => _refresh(),
                ),
              ),
            const SizedBox(height: 12),
            Text(
              'Remaining: ${formatRupees(_remaining)}',
              style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: remainingColor),
            ),
            if (_needsCustomer)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text('Udhaar needs a customer name',
                    style: TextStyle(color: Colors.red, fontSize: 16)),
              ),
            if (credit != null) CreditBox(check: credit),
            if (_errorMessage != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(_errorMessage!,
                    style: const TextStyle(color: Colors.red, fontSize: 16)),
              ),
            const SizedBox(height: 16),
            BigButton(
              label: 'Save Sale',
              loading: _isSaving,
              onPressed: _canSave ? _save : null,
            ),
            if (credit != null && credit.isBlocked) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _formReady ? () => _overrideAndSave(credit) : null,
                icon: const Icon(Icons.lock_open),
                label: const Text('Override & Save',
                    style: TextStyle(fontSize: 20)),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 60),
                  foregroundColor: Colors.red.shade700,
                  side: BorderSide(color: Colors.red.shade700),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 39000 paisa -> "390", 39050 -> "390.50" (for a text field).
String _rupeesText(int paisa) => paisa % 100 == 0
    ? '${paisa ~/ 100}'
    : '${paisa ~/ 100}.${(paisa % 100).toString().padLeft(2, '0')}';
