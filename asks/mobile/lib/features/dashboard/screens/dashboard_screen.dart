// ASKS - Dashboard / home screen (Step 3)
// Paper Screen 2: aaj ki sale, payment ka tafseel, naya udhaar, aur quick
// buttons. Jin features ki screens abhi nahi bani, un ke buttons band
// (grey) hain; har step ke saath khulte jayenge.
// Step 7: Speak (paper Screen 2) aur Photo (user ka faisla, paper Screen 2
// mein nahi) khul gaye; DUKAAN BAND (Step 10) apni alag line mein.
// Step 10: DUKAAN BAND aur Reports khul gaye. Din band ho to upar banner,
// aur Add Sale / Speak / Photo naya entry nahi kholte.
// Step 12: sirf wo buttons jo is shakhs ko allowed hain (Owner ko sab, plus
// upar Owner menu mein Staff aur Audit Trail); upar naam / role aur Logout.
// Step 13: "Ask" (Screen 12, AI Business Assistant) sab ke liye.
// UI pass: TODAY ek rangeen card, buttons icon wale tiles (3 ek line mein),
// DUKAAN BAND neeche poori chaurai mein (paper Req. 18: icons, simple colors).

import 'package:asks/core/widgets/speak_button.dart';
import 'package:flutter/material.dart';
import '../../../core/i18n/tr.dart';
import '../../../core/session/session.dart';
import '../../insights/screens/business_history_screen.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/big_button.dart';
import '../../ai/screens/ai_entry_screen.dart';
import '../../ai/screens/assistant_screen.dart';
import '../../audit/screens/audit_trail_screen.dart';
import '../../auth/models/permissions.dart';
import '../../auth/models/user_model.dart';
import '../../auth/screens/login_screen.dart';
import '../../closing/models/closing_summary.dart';
import '../../closing/screens/dukaan_band_screen.dart';
import '../../closing/services/closing_service.dart';
import '../../closing/services/day_lock.dart';
import '../../customers/screens/customer_list_screen.dart';
import '../../customers/services/reminder_service.dart';
import '../../inventory/screens/inventory_screen.dart';
import '../../payments/screens/payments_overview_screen.dart';
import '../../reports/screens/reports_screen.dart';
import '../../settings/screens/settings_screen.dart';
import '../../settings/services/settings_service.dart';
import '../../staff/screens/staff_screen.dart';
import '../../suppliers/screens/supplier_list_screen.dart';
import '../../transactions/screens/new_sale_screen.dart';
import '../models/today_summary.dart';
import 'dashboard_header.dart';
import '../services/dashboard_service.dart';

class DashboardScreen extends StatefulWidget {
  final UserModel user;

  const DashboardScreen({super.key, required this.user});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final _service = DashboardService();
  TodaySummary? _summary;
  ClosingRecord? _closing; // today's CLOSING row, if any
  String? _shopName;
  String? _error;

  bool get _dayClosed => _closing?.confirmed ?? false;

  UserModel get _user => widget.user;

  // Auto payment reminders: sent when the app opens and when it comes back
  // to the front (ReminderService skips customers not due yet).
  late final AppLifecycleListener _lifecycle =
      AppLifecycleListener(onResume: _sendAutoReminders);

  Future<void> _sendAutoReminders() async {
    try {
      final sent = (await ReminderService().runAutoReminders()).sent.length;
      if (sent > 0 && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Auto reminder sent to $sent '
                '${sent == 1 ? 'customer' : 'customers'}')));
      }
    } catch (_) {
      // A reminder problem must never stop the Dashboard.
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _lifecycle;
    _sendAutoReminders();
    // The Dashboard is the logged-in person's home: inner screens and
    // services read who it is from Session.
    Session.current = widget.user;
    _load();
  }

  void _logout() {
    Session.current = null;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  /// Opens a screen without the last "Saved" message covering it.
  NavigatorState get _nav {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    return Navigator.of(context);
  }

  Future<void> _openStaff() async {
    await _nav.push<void>(
      MaterialPageRoute(builder: (_) => StaffScreen(owner: _user)),
    );
  }

  Future<void> _openSettings() async {
    await _nav.push<void>(
      MaterialPageRoute(builder: (_) => SettingsScreen(user: _user)),
    );
    // Shop name / language may have changed.
    if (mounted) await _load();
  }

  Future<void> _openAudit() async {
    await _nav.push<void>(
      MaterialPageRoute(builder: (_) => const AuditTrailScreen()),
    );
  }

  Future<void> _load() async {
    try {
      final summary = await _service.loadToday(widget.user.shopId);
      final closing = await ClosingService().todayRecord();
      String? shopName;
      try {
        shopName = (await SettingsService().loadShop()).name;
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _summary = summary;
        _closing = closing;
        _shopName = shopName ?? _shopName;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not load today: $e');
    }
  }

  /// True (and a message) when today is closed: no new entries.
  bool _refuseIfClosed() {
    if (!_dayClosed) return false;
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(const DayClosedException().message)));
    return true;
  }

  Future<void> _addSale() async {
    if (_refuseIfClosed()) return;
    final saved = await _nav.push<bool>(
      MaterialPageRoute(
        builder: (_) => NewSaleScreen(
          shopId: widget.user.shopId,
          userId: widget.user.userId,
        ),
      ),
    );
    if (!mounted) return;
    if (saved == true) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Sale saved')));
      await _load();
    }
  }

  /// Speak / Photo (Step 7). Returns true when the filled form was saved.
  Future<void> _aiEntry(AiInput input) async {
    if (_refuseIfClosed()) return;
    final saved = await _nav.push<bool>(
      MaterialPageRoute(
        builder: (_) => AiEntryScreen(
          shopId: widget.user.shopId,
          userId: widget.user.userId,
          input: input,
        ),
      ),
    );
    if (!mounted) return;
    await _load();
    if (!mounted || saved != true) return;
    // Saying "Dukaan Band" (Step 10) closes the day instead of saving.
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_dayClosed ? 'Day closed' : 'Saved')));
  }

  Future<void> _dukaanBand() async {
    final closed = await _nav.push<bool>(
      MaterialPageRoute(
        builder: (_) => DukaanBandScreen(userId: widget.user.userId),
      ),
    );
    if (!mounted) return;
    if (closed == true) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Day closed')));
    }
    await _load();
  }

  Future<void> _openHistory() async {
    await _nav.push<void>(
        MaterialPageRoute(builder: (_) => const BusinessHistoryScreen()));
  }

  Future<void> _openReports() async {
    await _nav.push<void>(
      MaterialPageRoute(
        builder: (_) => ReportsScreen(isOwner: widget.user.isOwner),
      ),
    );
  }

  Future<void> _openAssistant() async {
    await _nav.push<void>(
      MaterialPageRoute(builder: (_) => const AssistantScreen()),
    );
  }

  Future<void> _openKhata() async {
    await _nav.push<void>(
      MaterialPageRoute(builder: (_) => const CustomerListScreen()),
    );
  }

  Future<void> _openPayments() async {
    await _nav.push<void>(
      MaterialPageRoute(
        builder: (_) => PaymentsOverviewScreen(userId: widget.user.userId),
      ),
    );
    // Udhaar payments don't change today's sales, but refresh anyway.
    if (mounted) await _load();
  }

  Future<void> _openInventory() async {
    await _nav.push<void>(
      MaterialPageRoute(builder: (_) => const InventoryScreen()),
    );
  }

  Future<void> _openSuppliers() async {
    await _nav.push<void>(
      MaterialPageRoute(builder: (_) => const SupplierListScreen()),
    );
  }

  static const _weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  String get _todayText {
    final d = DateTime.now();
    return '${_weekdays[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]}';
  }

  /// One payment method on the TODAY card: coloured icon, name, amount.
  Widget _pill(String method, String label, int paisa) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 14,
            backgroundColor: Colors.white,
            child: Icon(methodIcons[method],
                size: 16, color: AppColors.method[method]),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        const TextStyle(fontSize: 13, color: Colors.white70)),
                Text(formatRupees(paisa),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Colors.white)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _pillRow(Widget a, Widget b) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(children: [
          Expanded(child: a),
          const SizedBox(width: 8),
          Expanded(child: b),
        ]),
      );

  /// Paper Screen 2 "TODAY": sales, the split by method, new Udhaar.
  Widget _todayCard(TodaySummary? s) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        gradient: AppColors.brandGradient,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.seed.withValues(alpha: 0.30),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('TODAY'.tr,
                  style: const TextStyle(
                      fontSize: 15,
                      letterSpacing: 2,
                      fontWeight: FontWeight.w800,
                      color: Colors.white)),
              const Spacer(),
              Text(_todayText,
                  style: const TextStyle(fontSize: 14, color: Colors.white70)),
            ],
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!,
                  style: const TextStyle(color: Colors.white, fontSize: 16)),
            )
          else if (s == null)
            const Padding(
              padding: EdgeInsets.all(24),
              child:
                  Center(child: CircularProgressIndicator(color: Colors.white)),
            )
          else ...[
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('Sales'.tr,
                      style:
                          const TextStyle(fontSize: 16, color: Colors.white70)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FittedBox(
                    alignment: Alignment.centerLeft,
                    fit: BoxFit.scaleDown,
                    child: Text(formatRupees(s.sales),
                        style: const TextStyle(
                            fontSize: 36,
                            fontWeight: FontWeight.w800,
                            color: Colors.white)),
                  ),
                ),
                // Reads the whole TODAY card out loud.
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: SpeakButton(
                    compact: true,
                    lines: () => [
                      ('TODAY', ''),
                      ('Sales', formatRupees(s.sales)),
                      ('Cash', formatRupees(s.cash)),
                      ('Easypaisa', formatRupees(s.easypaisa)),
                      ('JazzCash', formatRupees(s.jazzcash)),
                      ('Bank', formatRupees(s.bank)),
                      ('Udhaar (new credit)', formatRupees(s.udhaar)),
                    ],
                  ),
                ),
              ],
            ),
            _pillRow(_pill('cash', 'Cash'.tr, s.cash),
                _pill('easypaisa', 'Easypaisa'.tr, s.easypaisa)),
            _pillRow(_pill('jazzcash', 'JazzCash'.tr, s.jazzcash),
                _pill('bank', 'Bank'.tr, s.bank)),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.udhaar,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Icon(methodIcons['udhaar'], color: Colors.white, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('Udhaar (new credit)'.tr,
                        style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: Colors.white)),
                  ),
                  Text(formatRupees(s.udhaar),
                      style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: Colors.white)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _closedBanner() {
    return Card(
      color: AppColors.surfaceTint,
      child: ListTile(
        leading: const CircleAvatar(
          backgroundColor: AppColors.seed,
          child: Icon(Icons.lock_rounded, color: Colors.white),
        ),
        title: Text('Day Summary: today is closed'.tr,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
        subtitle: Text(
          'Cash ${differenceLabel(_closing!.differencePaisa, formatRupees)}',
          style: const TextStyle(fontSize: 15),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: _dukaanBand,
      ),
    );
  }

  /// The tiles this person may use, three per row in the paper's order,
  /// then Ask (Step 13, everyone; each answer checks its own permission);
  /// DUKAAN BAND below on its own line. (The Owner's Staff / Audit Trail
  /// are in the top menu so today's figures and buttons fit one screen.)
  List<Widget> _buttons() {
    final u = _user;
    final tiles = <Widget>[
      if (u.can(Permission.sales))
        ActionTile(
            label: 'Add Sale'.tr,
            icon: Icons.add_shopping_cart_rounded,
            color: AppColors.seed,
            onPressed: _addSale),
      if (u.can(Permission.khata))
        ActionTile(
            label: 'Khata'.tr,
            icon: Icons.menu_book_rounded,
            color: AppColors.udhaar,
            onPressed: _openKhata),
      if (u.can(Permission.payments))
        ActionTile(
            label: 'Payment'.tr,
            icon: Icons.account_balance_wallet_rounded,
            color: const Color(0xFF00897B),
            onPressed: _openPayments),
      if (u.can(Permission.inventory))
        ActionTile(
            label: 'Inventory'.tr,
            icon: Icons.inventory_2_rounded,
            color: const Color(0xFF6D4C9F),
            onPressed: _openInventory),
      if (u.can(Permission.suppliers))
        ActionTile(
            label: 'Suppliers'.tr,
            icon: Icons.local_shipping_rounded,
            color: const Color(0xFF8D6E63),
            onPressed: _openSuppliers),
      if (u.can(Permission.reports))
        ActionTile(
            label: 'Reports'.tr,
            icon: Icons.bar_chart_rounded,
            color: AppColors.bank,
            onPressed: _openReports),
      if (u.can(Permission.reports))
        ActionTile(
            label: 'History'.tr,
            icon: Icons.insights_rounded,
            color: const Color(0xFF00838F),
            onPressed: _openHistory),
      if (u.can(Permission.sales)) ...[
        ActionTile(
            label: 'Speak'.tr,
            icon: Icons.mic_rounded,
            color: const Color(0xFFD81B60),
            onPressed: () => _aiEntry(AiInput.voice)),
        ActionTile(
            label: 'Photo'.tr,
            icon: Icons.photo_camera_rounded,
            color: const Color(0xFFEF6C00),
            onPressed: () => _aiEntry(AiInput.photo)),
      ],
      ActionTile(
          label: 'Ask'.tr,
          icon: Icons.auto_awesome_rounded,
          color: const Color(0xFF3949AB),
          onPressed: _openAssistant),
    ];
    const perRow = 3;
    return [
      for (var i = 0; i < tiles.length; i += perRow)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(
            children: [
              // A short last row shares the full width.
              for (var k = i; k < i + perRow && k < tiles.length; k++) ...[
                if (k > i) const SizedBox(width: 10),
                Expanded(child: tiles[k]),
              ],
            ],
          ),
        ),
      if (u.can(Permission.dukaanBand))
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: BigButton(
            label: 'DAY SUMMARY'.tr,
            icon: Icons.storefront_rounded,
            color: const Color(0xFF263238),
            onPressed: _dukaanBand,
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 12,
        toolbarHeight: 64,
        flexibleSpace: const DecoratedBox(
          decoration: BoxDecoration(gradient: AppColors.brandGradient),
        ),
        title: DashboardHeaderTitle(
          shopName: _shopName,
          userName: _user.name,
          roleLabel: _user.roleLabel,
        ),
        actions: [
          if (_user.isOwner)
            PopupMenuButton<VoidCallback>(
              tooltip: 'Owner menu',
              padding: EdgeInsets.zero,
              icon: const Icon(Icons.admin_panel_settings_rounded),
              onSelected: (open) => open(),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: _openStaff,
                  child: ListTile(
                    leading: const Icon(Icons.group_rounded),
                    title:
                        Text('Staff'.tr, style: const TextStyle(fontSize: 18)),
                  ),
                ),
                PopupMenuItem(
                  value: _openAudit,
                  child: ListTile(
                    leading: const Icon(Icons.history_rounded),
                    title: Text('Audit Trail'.tr,
                        style: const TextStyle(fontSize: 18)),
                  ),
                ),
              ],
            ),
          IconButton(
            tooltip: 'Settings',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.settings_rounded),
            onPressed: _openSettings,
          ),
          IconButton(
            tooltip: 'Logout',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.logout_rounded),
            onPressed: _logout,
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            children: [
              if (_dayClosed) _closedBanner(),
              _todayCard(_summary),
              ..._buttons(),
            ],
          ),
        ),
      ),
    );
  }
}
