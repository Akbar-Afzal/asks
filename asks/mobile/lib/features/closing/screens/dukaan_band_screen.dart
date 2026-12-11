import 'package:asks/features/closing/screens/cash_difference_help.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:asks/core/i18n/tr.dart';
import 'package:asks/core/theme/app_theme.dart';
import 'package:asks/core/utils/money.dart';
import 'package:asks/core/widgets/ui_kit.dart';
import 'package:asks/features/ai/services/voice_reply_service.dart';
import 'package:asks/features/closing/models/closing_summary.dart';
import 'package:asks/features/closing/screens/day_entries_screen.dart';
import 'package:asks/features/closing/screens/day_export_sheet.dart';
import 'package:asks/features/closing/screens/day_widgets.dart';
import 'package:asks/features/closing/services/closing_service.dart';
import 'package:asks/features/inventory/models/product_model.dart'
    show formatQty;
import 'package:asks/features/reports/models/financials.dart';
import 'package:asks/features/reports/screens/report_charts.dart';
import 'package:asks/features/reports/services/report_service.dart';

/// Paper Screen 11: Day Summary (was "Dukaan Band"; Day Closing).
/// Download (app bar and a button): the whole day as PDF / CSV, saved on
/// the phone or shared.
///   Date: Today / Sales | Payments | New Udhaar | Expenses / Cash + Digital
///   Opening Cash  Expected Cash / Actual Cash  Difference
///   [ VIEW FULL DAY ] [ CONFIRM & CLOSE ]  (fixed bar at the bottom)
/// Also shows the day's products sold, Udhaar, suppliers, damaged /
/// expired and the stock left.
/// Requirement 20: the summary is shown AND spoken (speaker button; by
/// itself when opened by the spoken command). Section 7.3: the shopkeeper
/// enters the cash counted, sees shortage / surplus and confirms; then the
/// day is locked. A closed day shows its saved figures and the Owner's
/// "Reopen" (PIN, Audit Log).
class DukaanBandScreen extends StatefulWidget {
  const DukaanBandScreen({super.key, this.userId, this.speakOnOpen = false});

  final String? userId;
  final bool speakOnOpen;

  @override
  State<DukaanBandScreen> createState() => _DukaanBandScreenState();
}

class _DukaanBandScreenState extends State<DukaanBandScreen> {
  final _service = ClosingService();
  final _reply = VoiceReplyService();
  final _actual = TextEditingController();
  final _actualFocus = FocusNode();

  /// CONFIRM & CLOSE pressed before the cash was counted.
  bool _needCount = false;

  ClosingSummary? _summary;
  ClosingRecord? _record; // today's row, if any
  String _language = 'en';
  bool _loading = true;
  bool _closing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load(speak: widget.speakOnOpen);
  }

  @override
  void dispose() {
    _reply.stop();
    _actual.dispose();
    _actualFocus.dispose();
    super.dispose();
  }

  Future<void> _load({bool speak = false}) async {
    try {
      final info = await ReportService().shopInfo();
      final summary = await _service.todaySummary();
      final record = await _service.todayRecord();
      if (!mounted) return;
      setState(() {
        _language = info.language;
        _summary = summary;
        _record = record;
        _loading = false;
        _error = null;
      });
      if (speak && !_closed) _speak();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load today: $e';
      });
    }
  }

  bool get _closed => _record?.confirmed ?? false;

  int? get _actualPaisa {
    if (_actual.text.trim().isEmpty) return null;
    return parseRupeesToPaisa(_actual.text);
  }

  /// [tapped]: the speaker button was pressed, so it speaks even when
  /// Settings > Speak replies is off (that switch only silences the
  /// automatic reading when the screen opens).
  void _speak({bool tapped = false}) {
    final s = _summary;
    if (s == null) return;
    _reply.say((lang) => closingSentence(s, _actualPaisa, lang), _language,
        force: tapped);
  }

  Future<void> _confirmAndClose() async {
    final actual = _actualPaisa;
    final s = _summary;
    if (s == null) return;
    if (actual == null) {
      setState(() => _needCount = true);
      _actualFocus.requestFocus();
      return;
    }
    final d = s.day;
    final diff = s.differenceFor(actual);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        icon: const Icon(Icons.lock_rounded, size: 36, color: AppColors.seed),
        title: const Text('Close the day?'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            KeyValueRow('Sales', formatRupees(d.salesPaisa)),
            KeyValueRow('New Udhaar', formatRupees(d.udhaarGivenPaisa)),
            KeyValueRow(
                'Udhaar recovered', formatRupees(d.udhaarRecoveredPaisa)),
            KeyValueRow('Expenses', formatRupees(d.expensesPaisa)),
            KeyValueRow('Items sold', formatQty(d.itemsSoldCount)),
            const Divider(),
            KeyValueRow('Expected cash', formatRupees(s.expectedPaisa)),
            KeyValueRow('Counted cash', formatRupees(actual), bold: true),
            KeyValueRow('Result', differenceLabel(diff, formatRupees),
                bold: true, color: _diffColor(diff)),
            const SizedBox(height: 10),
            Text(
              'Only the Owner can reopen the day.',
              style: TextStyle(fontSize: 14, color: AppColors.muted),
            ),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(c).pop(false),
              child: const Text('Cancel')),
          FilledButton.icon(
              onPressed: () => Navigator.of(c).pop(true),
              icon: const Icon(Icons.check_rounded),
              label: const Text('CLOSE DAY')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _closing = true;
      _error = null;
    });
    await _reply.stop();
    try {
      await _service.closeToday(actualCashPaisa: actual, userId: widget.userId);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _closing = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _reopen() async {
    final reopened = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ReopenDialog(service: _service),
    );
    if (reopened == true && mounted) {
      _actual.clear();
      setState(() => _loading = true);
      await _load();
    }
  }

  Future<void> _viewFullDay() async {
    await _reply.stop();
    if (!mounted) return;
    await Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => const DayEntriesScreen()));
  }

  Future<void> _download() async {
    await _reply.stop();
    if (!mounted) return;
    await showDaySummaryExport(context,
        countedPaisa: _closed ? null : _actualPaisa);
  }

  Widget _exportMenu() => IconButton(
        tooltip: 'Download Day Summary'.tr,
        icon: const Icon(Icons.download_rounded),
        onPressed: _summary == null ? null : _download,
      );

  Widget _downloadButton() => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: OutlinedButton.icon(
          onPressed: _download,
          icon: const Icon(Icons.download_rounded),
          label: Text('Download Day Summary'.tr),
          style:
              OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
        ),
      );

  // ---- UI ----

  Color _diffColor(int diff) => diff < 0
      ? Colors.red.shade700
      : diff > 0
          ? Colors.orange.shade800
          : Colors.green.shade700;

  Widget _tiles(ReportData d) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(children: [
        tilePair(
          DayTile(
              label: '${'Sales'.tr} (${d.saleCount})',
              value: formatRupees(d.salesPaisa),
              icon: Icons.point_of_sale_rounded,
              color: AppColors.seed),
          DayTile(
              label: 'Payments'.tr,
              value: formatRupees(d.udhaarRecoveredPaisa),
              icon: Icons.call_received_rounded,
              color: AppColors.cash),
        ),
        tilePair(
          DayTile(
              label: 'New Udhaar'.tr,
              value: formatRupees(d.udhaarGivenPaisa),
              icon: Icons.menu_book_rounded,
              color: AppColors.udhaar),
          DayTile(
              label: 'Expenses'.tr,
              value: formatRupees(d.expensesPaisa),
              icon: Icons.receipt_long_rounded,
              color: Colors.red.shade600),
        ),
        tilePair(
          DayTile(
              label: 'Items sold'.tr,
              value: formatQty(d.itemsSoldCount),
              icon: Icons.shopping_basket_rounded,
              color: AppColors.bank),
          DayTile(
              label: 'Bought from suppliers'.tr,
              value: formatRupees(d.purchasedPaisa),
              icon: Icons.local_shipping_rounded,
              color: Colors.purple.shade400),
        ),
      ]),
    );
  }

  Widget _cashCard(ReportData d) => SectionCard(
        title: 'Cash + Digital'.tr,
        icon: Icons.account_balance_wallet_rounded,
        color: AppColors.cash,
        children: [
          HBars(bars: [
            ChartSlice('Cash received', d.cashInPaisa, AppColors.cash),
            ChartSlice('Cash paid out', d.cashOutPaisa, Colors.red.shade600),
            ChartSlice('Easypaisa', d.receivedByMethod['easypaisa'] ?? 0,
                AppColors.easypaisa),
            ChartSlice('JazzCash', d.receivedByMethod['jazzcash'] ?? 0,
                AppColors.jazzcash),
            ChartSlice('Bank', d.receivedByMethod['bank'] ?? 0, AppColors.bank),
          ]),
        ],
      );

  List<Widget> _dayCards(ReportData d) => [
        ProductsSoldCard(d: d),
        UdhaarDayCard(d: d),
        SuppliersDayCard(d: d),
        LossesCard(d: d),
        StockLeftCard(d: d),
      ];

  Widget _closedView(ClosingRecord r, ReportData d) {
    final at = r.confirmedAt?.toLocal();
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        HeroCard(
          label: at == null ? r.date : '${r.date}, closed at ${_time(at)}',
          value: 'Today is closed',
          trailing:
              const Icon(Icons.lock_rounded, color: Colors.white, size: 36),
          stats: [
            HeroStat('Sales', formatRupees(r.totalSalesPaisa),
                Icons.point_of_sale_rounded),
            HeroStat('Counted cash', formatRupees(r.actualPaisa),
                Icons.payments_rounded),
            HeroStat('Expenses', formatRupees(r.expensesPaisa),
                Icons.receipt_long_rounded),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(children: [
            SectionCard(
              title: 'Cash count',
              icon: Icons.calculate_rounded,
              children: [
                KeyValueRow('New Udhaar', formatRupees(r.newUdhaarPaisa)),
                KeyValueRow(
                    'Udhaar recovered', formatRupees(r.udhaarRecoveredPaisa)),
                const Divider(),
                KeyValueRow('Opening cash', formatRupees(r.openingPaisa)),
                KeyValueRow('Expected cash', formatRupees(r.expectedPaisa)),
                KeyValueRow('Actual cash', formatRupees(r.actualPaisa),
                    bold: true),
                KeyValueRow('Difference',
                    differenceLabel(r.differencePaisa, formatRupees),
                    bold: true, color: _diffColor(r.differencePaisa)),
              ],
            ),
            ..._dayCards(d),
            _downloadButton(),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _viewFullDay,
              icon: const Icon(Icons.list_alt_rounded),
              label: const Text('VIEW FULL DAY'),
              style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(56)),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _reopen,
              icon: const Icon(Icons.lock_open_rounded),
              label: const Text('Reopen day (Owner PIN)'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
                foregroundColor: Colors.red.shade700,
                side: BorderSide(color: Colors.red.shade700),
              ),
            ),
          ]),
        ),
      ],
    );
  }

  Widget _openView(ClosingSummary s) {
    final d = s.day;
    final actual = _actualPaisa;
    final invalid = _actual.text.trim().isNotEmpty && actual == null;
    final diff = actual == null ? null : s.differenceFor(actual);
    return ListView(
      padding: const EdgeInsets.only(bottom: 16),
      children: [
        HeroCard(
          label: 'Date: Today (${ReportPeriod.sqlDate(d.period.from)})',
          value: formatRupees(d.salesPaisa),
          speakable: false, // its own speaker says the full summary
          trailing: Material(
            color: Colors.white.withValues(alpha: 0.18),
            shape: const CircleBorder(),
            child: IconButton(
              tooltip: 'Say the summary'.tr,
              icon: const Icon(Icons.volume_up_rounded,
                  color: Colors.white, size: 28),
              onPressed: () => _speak(tapped: true),
            ),
          ),
          stats: [
            HeroStat(
                'Cash in', formatRupees(d.cashInPaisa), Icons.payments_rounded),
            HeroStat('Digital', formatRupees(d.digitalReceivedPaisa),
                Icons.phone_android_rounded),
            HeroStat('Net profit', formatRupees(d.netProfitPaisa),
                Icons.trending_up_rounded),
          ],
        ),
        _tiles(d),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _cashCard(d),
              ..._dayCards(d),
              SectionCard(
                title: 'Count the cash'.tr,
                icon: Icons.calculate_rounded,
                children: [
                  KeyValueRow(
                      'Opening cash',
                      s.openingPaisa == null
                          ? 'Not entered (Rs. 0)'
                          : formatRupees(s.openingPaisa!)),
                  KeyValueRow('Expected cash', formatRupees(s.expectedPaisa),
                      bold: true),
                  const SizedBox(height: 10),
                  TextField(
                    key: const Key('actualCash'),
                    controller: _actual,
                    focusNode: _actualFocus,
                    style: const TextStyle(
                        fontSize: 22, fontWeight: FontWeight.w600),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    ],
                    decoration: InputDecoration(
                      labelText: 'Actual cash (counted in the drawer)',
                      prefixIcon: const Icon(Icons.payments_rounded),
                      prefixText: 'Rs. ',
                      errorText: invalid ? 'Invalid amount' : null,
                    ),
                    onChanged: (_) => setState(() => _needCount = false),
                  ),
                  if (_needCount)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                          'Count the cash in the drawer and enter it first.',
                          style: TextStyle(color: Colors.red.shade700)),
                    ),
                  if (diff != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _diffColor(diff).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: KeyValueRow(
                          'Difference', differenceLabel(diff, formatRupees),
                          bold: true, color: _diffColor(diff)),
                    ),
                    CashDifferenceHelp(
                      differencePaisa: diff,
                      color: _diffColor(diff),
                      onViewDay: _viewFullDay,
                    ),
                  ],
                ],
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_error!,
                      style: const TextStyle(color: Colors.red, fontSize: 16)),
                ),
              _downloadButton(),
            ],
          ),
        ),
      ],
    );
  }

  /// Always visible at the bottom while the day is open.
  Widget _bottomBar() {
    return Material(
      elevation: 10,
      color: AppColors.card,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(children: [
            Expanded(
              flex: 2,
              child: OutlinedButton.icon(
                onPressed: _viewFullDay,
                icon: const Icon(Icons.list_alt_rounded),
                label: const FittedBox(child: Text('VIEW FULL DAY')),
                style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(56)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 3,
              child: FilledButton.icon(
                onPressed: _closing ? null : _confirmAndClose,
                icon: _closing
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.lock_rounded),
                label: const FittedBox(child: Text('CONFIRM & CLOSE')),
                style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(56)),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = _summary;
    final r = _record;
    final open = !_loading && s != null && !(r != null && r.confirmed);
    return Scaffold(
      appBar: AppBar(title: Text('Day Summary'.tr), actions: [_exportMenu()]),
      bottomNavigationBar: open ? _bottomBar() : null,
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : s == null
                ? Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(_error ?? 'Could not load today.',
                        style:
                            const TextStyle(color: Colors.red, fontSize: 16)),
                  )
                : (r != null && r.confirmed)
                    ? _closedView(r, s.day)
                    : _openView(s),
      ),
    );
  }
}

String _time(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// Owner PIN + reason. Three wrong PINs close the dialog.
class _ReopenDialog extends StatefulWidget {
  const _ReopenDialog({required this.service});

  final ClosingService service;

  @override
  State<_ReopenDialog> createState() => _ReopenDialogState();
}

class _ReopenDialogState extends State<_ReopenDialog> {
  static const _maxTries = 3;
  final _pin = TextEditingController();
  final _reason = TextEditingController();
  int _wrong = 0;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _pin.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_pin.text.length != 4) {
      setState(() => _error = 'Enter the 4-digit Owner PIN.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final ok = await widget.service
          .reopenToday(pin: _pin.text, reason: _reason.text);
      if (!mounted) return;
      if (ok) {
        Navigator.of(context).pop(true);
        return;
      }
      _wrong++;
      if (_wrong >= _maxTries) {
        Navigator.of(context).pop(false);
        return;
      }
      setState(() {
        _busy = false;
        _pin.clear();
        _error = 'Wrong PIN, or not the Owner. '
            '${_maxTries - _wrong} tries left.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Reopen today'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Saved in the Audit Log.',
              style: TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _pin,
              autofocus: true,
              obscureText: true,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(4),
              ],
              style: const TextStyle(fontSize: 22),
              decoration: const InputDecoration(labelText: 'Owner PIN'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _reason,
              style: const TextStyle(fontSize: 18),
              decoration: const InputDecoration(
                labelText: 'Reason (optional)',
                helperText: 'Saved in the Audit Log',
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!,
                    style: const TextStyle(color: Colors.red, fontSize: 15)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: const Text('REOPEN'),
        ),
      ],
    );
  }
}
