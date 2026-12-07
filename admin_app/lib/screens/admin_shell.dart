import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/admin_api.dart';
import '../core/admin_state.dart';
import '../widgets/admin_update_dialog.dart';
import 'admin_modules_1.dart';
import 'admin_modules_2.dart';
import 'pnl_report_screen.dart';

class AdminShell extends StatefulWidget {
  final AdminApi api;
  final AdminState state;
  final VoidCallback onLogout;
  final VoidCallback onManualLock;
  const AdminShell({super.key, required this.api, required this.state, required this.onLogout, required this.onManualLock});

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  final GlobalKey<OrdersManagerScreenState> _pendingKey = GlobalKey<OrdersManagerScreenState>();
  final GlobalKey<UsersManagerTabState> _usersKey = GlobalKey<UsersManagerTabState>();
  int _tab = 0;
  String _usersInitialFilter = 'ALL';
  Map<String, dynamic> _dash = {};
  int _pendingBadge = 0;
  String _lastAlertId = '';
  String? _liveBannerText;
  bool _serverOnline = true;
  bool _notifPermGranted = true;
  Timer? _pollTimer;
  DateTime? _lastBackPress;

  @override
  void initState() {
    super.initState();
    _initNotif();
    _loadDashboard();
    _pollTimer = Timer.periodic(const Duration(seconds: 6), (_) => _pollLiveAlerts());
  }

  Future<void> _initNotif() async {
    await NativeAdminNotifier.requestPermission();
    final ok = await NativeAdminNotifier.hasPermission();
    if (widget.state.bgAlertsEnabled && widget.api.token.isNotEmpty) {
      await NativeAdminNotifier.startBackgroundService(AdminApi.baseUrl, widget.api.token);
    }
    if (mounted) setState(() => _notifPermGranted = ok);
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadDashboard() async {
    try {
      final online = await widget.api.checkServerOnline();
      final d = await widget.api.getDashboard();
      if (mounted) {
        setState(() {
          _serverOnline = online;
          _dash = d;
          _pendingBadge = toIntSafe(d['pendingCount']);
        });
      }
    } catch (_) {
      if (mounted) setState(() => _serverOnline = false);
    }
  }

  Future<void> _pollLiveAlerts() async {
    try {
      final res = await widget.api.getPendingAlertSummary();
      final total = toIntSafe(res['totalPending']);
      final latestId = res['latestId']?.toString() ?? '';
      final latestSummary = res['latestSummary']?.toString() ?? '';

      if (mounted) {
        final isBrandNew = latestId.isNotEmpty && latestId != _lastAlertId && (_lastAlertId.isNotEmpty || total > _pendingBadge);
        if (isBrandNew) {
          await NativeAdminNotifier.show('নতুন রিকোয়েস্ট — AB Telecom 🔔', latestSummary);
          SystemSound.play(SystemSoundType.alert);
          HapticFeedback.heavyImpact();
          setState(() => _liveBannerText = latestSummary);
          _pendingKey.currentState?.reload();
          _loadDashboard();
        }
        setState(() {
          _serverOnline = true;
          _pendingBadge = total;
          if (latestId.isNotEmpty) _lastAlertId = latestId;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _serverOnline = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_tab != 0) { setState(() => _tab = 0); return; }
        final now = DateTime.now();
        if (_lastBackPress == null || now.difference(_lastBackPress!) > const Duration(seconds: 2)) {
          _lastBackPress = now;
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.state.t('অ্যাপ থেকে বের হতে আবার ব্যাক চাপুন', 'Press back again to exit')), duration: const Duration(seconds: 2)));
        } else {
          SystemNavigator.pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          flexibleSpace: Container(decoration: const BoxDecoration(gradient: AdminColors.headerGradient)),
          foregroundColor: Colors.white,
          title: Row(
            children: [
              Container(padding: const EdgeInsets.all(2), decoration: BoxDecoration(color: Colors.white.withAlpha(40), borderRadius: BorderRadius.circular(10)), child: ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.asset('assets/images/app_icon.png', width: 32, height: 32))),
              const SizedBox(width: 10),
              const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('AB Telecom Admin', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16.5)), Text('Security Hardened v7', style: TextStyle(fontSize: 10.5, color: Colors.white70, fontWeight: FontWeight.w600))]),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'Check for Update',
              icon: const Icon(Icons.system_update_rounded, color: Colors.white),
              onPressed: () => showDialog(context: context, barrierDismissible: false, builder: (_) => AdminInAppUpdateDialog(api: widget.api, state: widget.state)),
            ),
            Stack(
              children: [
                IconButton(icon: const Icon(Icons.notifications_active_rounded, color: AdminColors.gold), onPressed: () { setState(() { _liveBannerText = null; _tab = 2; }); _pendingKey.currentState?.reload(); }),
                if (_pendingBadge > 0) Positioned(right: 6, top: 6, child: Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: Colors.redAccent, borderRadius: BorderRadius.circular(12)), child: Text('$_pendingBadge', style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w900)))),
              ],
            ),
            IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: () { _loadDashboard(); _pollLiveAlerts(); _pendingKey.currentState?.reload(); _usersKey.currentState?.reload(); }),
          ],
        ),
        body: Column(
          children: [
            if (_liveBannerText != null)
              Material(
                color: Colors.redAccent,
                child: InkWell(
                  onTap: () { setState(() { _liveBannerText = null; _tab = 2; }); _pendingKey.currentState?.reload(); },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Row(children: [const Icon(Icons.bolt_rounded, color: Colors.amberAccent), const SizedBox(width: 8), Expanded(child: Text('নতুন রিকোয়েস্ট! $_liveBannerText', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5))), IconButton(icon: const Icon(Icons.close, color: Colors.white, size: 18), onPressed: () => setState(() => _liveBannerText = null))]),
                  ),
                ),
              ),
            Expanded(
              child: IndexedStack(
                index: _tab,
                children: [
                  _buildDashboardTab(),
                  UsersManagerTab(key: _usersKey, api: widget.api, state: widget.state, initialFilter: _usersInitialFilter),
                  OrdersManagerScreen(key: _pendingKey, api: widget.api, state: widget.state, initialStatus: 'PENDING', embedded: true, onDataChanged: _loadDashboard),
                  AdminSettingsTab(api: widget.api, state: widget.state, onLogout: widget.onLogout, onManualLock: widget.onManualLock),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: _buildFloatingBottomBar(),
      ),
    );
  }

  Widget _buildFloatingBottomBar() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final items = [
      {'icon': Icons.dashboard_rounded, 'label': widget.state.t('ড্যাশবোর্ড', 'Home'), 'color': AdminColors.brightBlue},
      {'icon': Icons.people_rounded, 'label': widget.state.t('ইউজার', 'Users'), 'color': AdminColors.emerald},
      {'icon': Icons.pending_actions_rounded, 'label': widget.state.t('পেন্ডিং', 'Pending'), 'color': const Color(0xFFEA580C)},
      {'icon': Icons.settings_rounded, 'label': widget.state.t('সেটিংস', 'Settings'), 'color': const Color(0xFF7C3AED)},
    ];

    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(14, 4, 14, 10),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0E1B36) : Colors.white,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: isDark ? Colors.white.withAlpha(38) : AdminColors.brightBlue.withAlpha(35), width: 1.2),
          boxShadow: [BoxShadow(color: isDark ? Colors.black.withAlpha(115) : AdminColors.brightBlue.withAlpha(32), blurRadius: 20, offset: const Offset(0, 8))],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: List.generate(items.length, (i) {
            final selected = _tab == i;
            final col = items[i]['color'] as Color;
            return Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  setState(() {
                    _tab = i;
                    if (i == 1) _usersInitialFilter = 'ALL';
                  });
                  if (i == 0) _loadDashboard();
                  if (i == 1) _usersKey.currentState?.reload();
                  if (i == 2) _pendingKey.currentState?.reload();
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 5),
                  decoration: BoxDecoration(
                    gradient: selected ? LinearGradient(colors: [col, col.withAlpha(205)]) : null,
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: selected ? [BoxShadow(color: col.withAlpha(90), blurRadius: 10, offset: const Offset(0, 4))] : null,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Badge(
                        isLabelVisible: i == 2 && _pendingBadge > 0,
                        label: Text('$_pendingBadge', style: const TextStyle(fontSize: 9.5)),
                        child: Icon(items[i]['icon'] as IconData, size: 20, color: selected ? Colors.white : (isDark ? Colors.white70 : Colors.blueGrey.shade600)),
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          items[i]['label'] as String,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: selected ? Colors.white : (isDark ? Colors.white60 : Colors.blueGrey.shade600), fontSize: selected ? 11.5 : 10.5, fontWeight: selected ? FontWeight.w800 : FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }

  Widget _buildDashboardTab() {
    final balanced = _dash['ledgerBalanced'] != false;
    final totalMinusDue = toIntSafe(_dash['totalMinusDueMinor']);
    final minusCount = toIntSafe(_dash['minusUsersCount']);
    final dbProvider = _dash['dbProvider']?.toString() ?? 'Checking...';
    final isPermanentDb = _dash['isPermanentDb'] != false;
    final maintenanceOn = _dash['maintenanceMode'] == true;

    final modules = [
      {'title': widget.state.t('সার্ভিস কন্ট্রোল', 'Service Control'), 'sub': 'Active / Charge', 'icon': Icons.tune_rounded, 'colors': const [Color(0xFF4F46E5), Color(0xFF818CF8)], 'page': ServiceControlScreen(api: widget.api, state: widget.state)},
      {'title': widget.state.t('অফার ম্যানেজার', 'Offer Manager'), 'sub': 'Add / Edit Pack', 'icon': Icons.local_offer_rounded, 'colors': const [Color(0xFFEA580C), Color(0xFFFACC15)], 'page': OfferManagerScreen(api: widget.api, state: widget.state)},
      {'title': widget.state.t('মাই শপ ম্যানেজার', 'My Shop Manager'), 'sub': 'Products & Stock', 'icon': Icons.storefront_rounded, 'colors': const [Color(0xFF059669), Color(0xFF34D399)], 'page': ShopManagerScreen(api: widget.api, state: widget.state)},
      {'title': widget.state.t('অর্ডার ও হিস্টরি', 'Orders & History'), 'sub': 'Approve / Cancel', 'icon': Icons.receipt_long_rounded, 'colors': const [Color(0xFF1D4ED8), Color(0xFF38BDF8)], 'page': OrdersManagerScreen(api: widget.api, state: widget.state, initialStatus: 'ALL')},
      {'title': widget.state.t('ব্যালেন্স ও গেটওয়ে', 'Balance & Gateway'), 'sub': 'Send & Approve', 'icon': Icons.account_balance_wallet_rounded, 'colors': const [Color(0xFFD97706), Color(0xFFFDE047)], 'page': BalanceGatewayScreen(api: widget.api, state: widget.state)},
      {'title': widget.state.t('মেম্বারশিপ লেভেল', 'Membership Levels'), 'sub': 'Pro & Premium %', 'icon': Icons.workspace_premium_rounded, 'colors': const [Color(0xFF7C3AED), Color(0xFFC084FC)], 'page': MembershipAdminScreen(api: widget.api, state: widget.state)},
      {'title': widget.state.t('নোটিশ ও হেল্পলাইন', 'Notice & Helpline'), 'sub': 'Popup & Links', 'icon': Icons.campaign_rounded, 'colors': const [Color(0xFF0D9488), Color(0xFF2DD4BF)], 'page': NoticeHelplineScreen(api: widget.api, state: widget.state)},
      {'title': widget.state.t('লাভ-ক্ষতি রিপোর্ট', 'Profit & Loss'), 'sub': 'Daily / Monthly P&L', 'icon': Icons.bar_chart_rounded, 'colors': const [Color(0xFF0284C7), Color(0xFF38BDF8)], 'page': ProfitLossReportScreen(api: widget.api, state: widget.state)},
      {'title': widget.state.t('ডিভাইস ও অডিট', 'Device & Audit'), 'sub': 'Security Logs', 'icon': Icons.security_rounded, 'colors': const [Color(0xFFE11D48), Color(0xFFFB7185)], 'page': DeviceAuditScreen(api: widget.api, state: widget.state)},
    ];

    return RefreshIndicator(
      onRefresh: _loadDashboard,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () async {
                    await _loadDashboard();
                    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_serverOnline ? 'সার্ভার সংযুক্ত আছে ✅ ($dbProvider)' : 'সার্ভার অফলাইন ❌'), duration: const Duration(seconds: 2)));
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                    decoration: BoxDecoration(color: (_serverOnline ? AdminColors.emerald : Colors.redAccent).withAlpha(28), borderRadius: BorderRadius.circular(14), border: Border.all(color: _serverOnline ? AdminColors.emerald : Colors.redAccent, width: 1.2)),
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(_serverOnline ? Icons.cloud_done_rounded : Icons.cloud_off_rounded, color: _serverOnline ? AdminColors.emerald : Colors.redAccent, size: 18), const SizedBox(width: 6), Flexible(child: Text(_serverOnline ? widget.state.t('সার্ভার যুক্ত আছে', 'Server Online') : widget.state.t('সার্ভার অফলাইন', 'Server Offline'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _serverOnline ? AdminColors.emerald : Colors.redAccent), overflow: TextOverflow.ellipsis))]),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () async {
                    await NativeAdminNotifier.requestPermission();
                    final ok = await NativeAdminNotifier.hasPermission();
                    if (widget.api.token.isNotEmpty) await NativeAdminNotifier.startBackgroundService(AdminApi.baseUrl, widget.api.token);
                    setState(() => _notifPermGranted = ok);
                    await NativeAdminNotifier.show('AB Telecom অফলাইন অ্যালার্ট চালু 🔔', 'অ্যাপ বন্ধ থাকলেও নতুন রিকোয়েস্টের নোটিফিকেশন পাবেন।');
                    SystemSound.play(SystemSoundType.alert);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                    decoration: BoxDecoration(color: (_notifPermGranted ? AdminColors.gold : Colors.orange).withAlpha(28), borderRadius: BorderRadius.circular(14), border: Border.all(color: _notifPermGranted ? AdminColors.gold : Colors.orange, width: 1.2)),
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(_notifPermGranted ? Icons.notifications_active_rounded : Icons.notifications_off_rounded, color: _notifPermGranted ? AdminColors.gold : Colors.orange, size: 18), const SizedBox(width: 6), Flexible(child: Text(_notifPermGranted ? widget.state.t('অফলাইন অ্যালার্ট চালু', 'Offline Alerts On') : widget.state.t('অনুমতি দিন', 'Enable Alerts'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _notifPermGranted ? AdminColors.gold : Colors.orange), overflow: TextOverflow.ellipsis))]),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // DATABASE STORAGE SAFETY INDICATOR (Shows Neon Permanent vs Render Temp!)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: (isPermanentDb ? AdminColors.emerald : Colors.orange).withAlpha(26),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: isPermanentDb ? AdminColors.emerald : Colors.orange),
            ),
            child: Row(
              children: [
                Icon(isPermanentDb ? Icons.storage_rounded : Icons.warning_amber_rounded, color: isPermanentDb ? AdminColors.emerald : Colors.orange, size: 19),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isPermanentDb
                        ? 'স্থায়ী ক্লাউড ডেটাবেস: $dbProvider ✅'
                        : 'সতর্কতা: $dbProvider যুক্ত আছে! স্থায়ী করতে Render-এ Neon লিংক দিন।',
                    style: TextStyle(fontSize: 11.8, fontWeight: FontWeight.w800, color: isPermanentDb ? AdminColors.emerald : Colors.orange),
                  ),
                ),
              ],
            ),
          ),
          if (maintenanceOn) ...[
            const SizedBox(height: 8),
            InkWell(
              onTap: () => setState(() => _tab = 3),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(color: Colors.redAccent.withAlpha(35), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.redAccent)),
                child: Row(children: [const Icon(Icons.engineering_rounded, color: Colors.redAccent, size: 20), const SizedBox(width: 8), Expanded(child: Text(widget.state.t('Maintenance Mode চালু আছে! ইউজার অর্ডার বন্ধ। (সেটিংস থেকে বন্ধ করুন)', 'Maintenance Mode is ACTIVE! User orders paused.'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.redAccent)))]),
              ),
            ),
          ],
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            childAspectRatio: 1.65,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            children: [
              _statCard(widget.state.t('আজকের ব্যালেন্স অ্যাড', 'Today Balance Add'), widget.state.bdt(_dash['todayReceiveMinor'] ?? 0), Icons.account_balance_wallet_rounded, const [Color(0xFF1546C8), Color(0xFF0EA5E9)]),
              _statCard(widget.state.t('আজকের সাকসেস অর্ডার', 'Today Success Orders'), '${toIntSafe(_dash['todayOrdersCount'])} (${widget.state.bdt(_dash['todayOrdersMinor'] ?? 0)})', Icons.check_circle_rounded, const [Color(0xFF059669), Color(0xFF10B981)]),
              InkWell(onTap: () { setState(() => _tab = 2); _pendingKey.currentState?.reload(); }, child: _statCard(widget.state.t('পেন্ডিং রিকোয়েস্ট', 'Pending Requests'), '$_pendingBadge', Icons.hourglass_top_rounded, _pendingBadge > 0 ? const [Color(0xFFDC2626), Color(0xFFF97316)] : const [Color(0xFFD97706), Color(0xFFF59E0B)])),
              InkWell(onTap: () => setState(() { _usersInitialFilter = 'ALL'; _tab = 1; }), child: _statCard(widget.state.t('মোট ইউজার', 'Total Users'), '${toIntSafe(_dash['totalUsers'])}', Icons.groups_rounded, const [Color(0xFF4F46E5), Color(0xFF9333EA)])),
            ],
          ),
          const SizedBox(height: 10),
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => setState(() { _usersInitialFilter = 'MINUS'; _tab = 1; }),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(color: Colors.redAccent.withAlpha(28), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.redAccent)),
              child: Row(children: [const Icon(Icons.money_off_csred_rounded, color: Colors.redAccent, size: 22), const SizedBox(width: 10), Expanded(child: Text('${widget.state.t("মোট বাকি (মাইনাস ব্যালেন্স)", "Total Minus Due")}: -${widget.state.bdt(totalMinusDue)} ($minusCount জন ইউজার)', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13))), const Icon(Icons.chevron_right_rounded, color: Colors.redAccent)]),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(color: (balanced ? AdminColors.emerald : Colors.red).withAlpha(22), borderRadius: BorderRadius.circular(12), border: Border.all(color: balanced ? AdminColors.emerald : Colors.red)),
            child: Row(children: [Icon(balanced ? Icons.verified_rounded : Icons.warning_rounded, color: balanced ? AdminColors.emerald : Colors.red, size: 19), const SizedBox(width: 8), Expanded(child: Text(balanced ? 'Double-Entry Ledger: BALANCED (Debit = Credit)' : 'Ledger Imbalance Detected!', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: balanced ? AdminColors.emerald : Colors.red)))]),
          ),
          const SizedBox(height: 14),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, childAspectRatio: 1.18, crossAxisSpacing: 12, mainAxisSpacing: 12),
            itemCount: modules.length,
            itemBuilder: (_, i) {
              final m = modules[i];
              final colors = m['colors'] as List<Color>;
              return InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () async { await Navigator.push(context, MaterialPageRoute(builder: (_) => m['page'] as Widget)); _loadDashboard(); },
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AdminColors.cardBg(context),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AdminColors.cardBorder(context, colors.first), width: 1.3),
                    boxShadow: [BoxShadow(color: colors.first.withAlpha(24), blurRadius: 12, offset: const Offset(0, 5))],
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 50,
                        height: 50,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [BoxShadow(color: colors.first.withAlpha(85), blurRadius: 10, offset: const Offset(0, 4))],
                        ),
                        child: Icon(m['icon'] as IconData, color: Colors.white, size: 26),
                      ),
                      const SizedBox(height: 10),
                      Text(m['title'] as String, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5)),
                      const SizedBox(height: 2),
                      Text(m['sub'] as String, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _statCard(String title, String val, IconData icon, List<Color> colors) => Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
          borderRadius: BorderRadius.circular(18),
          boxShadow: [BoxShadow(color: colors.first.withAlpha(80), blurRadius: 12, offset: const Offset(0, 5))],
        ),
        child: Stack(
          children: [
            Positioned(right: -10, bottom: -10, child: Icon(icon, size: 64, color: Colors.white.withAlpha(32))),
            Padding(
              padding: const EdgeInsets.all(13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 11.5, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  FittedBox(child: Text(val, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900))),
                ],
              ),
            ),
          ],
        ),
      );
}
