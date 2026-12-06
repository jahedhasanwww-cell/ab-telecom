import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/admin_api.dart';
import '../core/admin_state.dart';
import 'admin_modules_1.dart';
import 'admin_modules_2.dart';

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
          backgroundColor: AdminColors.navy,
          foregroundColor: Colors.white,
          title: Row(children: [ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.asset('assets/images/app_icon.png', width: 32, height: 32)), const SizedBox(width: 10), const Text('AB Telecom Admin', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17))]),
          actions: [
            Stack(
              children: [
                IconButton(icon: const Icon(Icons.notifications_active_rounded, color: AdminColors.gold), onPressed: () => setState(() { _liveBannerText = null; _tab = 2; })),
                if (_pendingBadge > 0) Positioned(right: 6, top: 6, child: Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: Colors.redAccent, borderRadius: BorderRadius.circular(12)), child: Text('$_pendingBadge', style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w900)))),
              ],
            ),
            IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: () { _loadDashboard(); _pollLiveAlerts(); }),
          ],
        ),
        body: Column(
          children: [
            if (_liveBannerText != null)
              Material(
                color: Colors.redAccent,
                child: InkWell(
                  onTap: () => setState(() { _liveBannerText = null; _tab = 2; }),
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
                  UsersManagerTab(api: widget.api, state: widget.state, initialFilter: _usersInitialFilter),
                  OrdersManagerScreen(api: widget.api, state: widget.state, initialStatus: 'PENDING', embedded: true),
                  AdminSettingsTab(api: widget.api, state: widget.state, onLogout: widget.onLogout, onManualLock: widget.onManualLock),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) {
            setState(() {
              _tab = i;
              if (i == 1) _usersInitialFilter = 'ALL';
            });
            if (i == 0) _loadDashboard();
          },
          destinations: [
            NavigationDestination(icon: const Icon(Icons.dashboard_outlined), selectedIcon: const Icon(Icons.dashboard_rounded, color: AdminColors.gold), label: widget.state.t('ড্যাশবোর্ড', 'Dashboard')),
            NavigationDestination(icon: const Icon(Icons.people_outline), selectedIcon: const Icon(Icons.people_rounded, color: AdminColors.gold), label: widget.state.t('ইউজার', 'Users')),
            NavigationDestination(icon: Badge(isLabelVisible: _pendingBadge > 0, label: Text('$_pendingBadge'), child: const Icon(Icons.pending_actions_outlined)), selectedIcon: Badge(isLabelVisible: _pendingBadge > 0, label: Text('$_pendingBadge'), child: const Icon(Icons.pending_actions_rounded, color: AdminColors.gold)), label: widget.state.t('পেন্ডিং', 'Pending')),
            NavigationDestination(icon: const Icon(Icons.settings_outlined), selectedIcon: const Icon(Icons.settings_rounded, color: AdminColors.gold), label: widget.state.t('সেটিংস', 'Settings')),
          ],
        ),
      ),
    );
  }

  Widget _buildDashboardTab() {
    final balanced = _dash['ledgerBalanced'] != false;
    final totalMinusDue = toIntSafe(_dash['totalMinusDueMinor']);
    final minusCount = toIntSafe(_dash['minusUsersCount']);

    final modules = [
      {'title': widget.state.t('সার্ভিস কন্ট্রোল', 'Service Control'), 'icon': Icons.tune_rounded, 'color': const Color(0xFF4F46E5), 'page': ServiceControlScreen(api: widget.api, state: widget.state)},
      {'title': widget.state.t('অফার ম্যানেজার', 'Offer Manager'), 'icon': Icons.local_offer_rounded, 'color': Colors.deepOrange, 'page': OfferManagerScreen(api: widget.api, state: widget.state)},
      {'title': widget.state.t('মাই শপ ম্যানেজার', 'My Shop Manager'), 'icon': Icons.storefront_rounded, 'color': AdminColors.emerald, 'page': ShopManagerScreen(api: widget.api, state: widget.state)},
      {'title': widget.state.t('অর্ডার ও হিস্টরি', 'Orders & History'), 'icon': Icons.receipt_long_rounded, 'color': Colors.blue, 'page': OrdersManagerScreen(api: widget.api, state: widget.state, initialStatus: 'ALL')},
      {'title': widget.state.t('ব্যালেন্স ও গেটওয়ে', 'Balance & Gateway'), 'icon': Icons.account_balance_wallet_rounded, 'color': Colors.amber.shade700, 'page': BalanceGatewayScreen(api: widget.api, state: widget.state)},
      {'title': widget.state.t('মেম্বারশিপ লেভেল', 'Membership Levels'), 'icon': Icons.workspace_premium_rounded, 'color': Colors.purple, 'page': MembershipAdminScreen(api: widget.api, state: widget.state)},
      {'title': widget.state.t('নোটিশ ও হেল্পলাইন', 'Notice & Helpline'), 'icon': Icons.campaign_rounded, 'color': Colors.teal, 'page': NoticeHelplineScreen(api: widget.api, state: widget.state)},
      {'title': widget.state.t('ডিভাইস ও অডিট', 'Device & Audit'), 'icon': Icons.security_rounded, 'color': Colors.redAccent, 'page': DeviceAuditScreen(api: widget.api, state: widget.state)},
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
                  borderRadius: BorderRadius.circular(12),
                  onTap: () async {
                    await _loadDashboard();
                    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_serverOnline ? 'সার্ভার সংযুক্ত আছে ✅' : 'সার্ভার অফলাইন ❌'), duration: const Duration(seconds: 2)));
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                    decoration: BoxDecoration(color: (_serverOnline ? AdminColors.emerald : Colors.redAccent).withAlpha(32), borderRadius: BorderRadius.circular(12), border: Border.all(color: _serverOnline ? AdminColors.emerald : Colors.redAccent)),
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(_serverOnline ? Icons.cloud_done_rounded : Icons.cloud_off_rounded, color: _serverOnline ? AdminColors.emerald : Colors.redAccent, size: 18), const SizedBox(width: 6), Flexible(child: Text(_serverOnline ? widget.state.t('সার্ভার যুক্ত আছে', 'Server Online') : widget.state.t('সার্ভার অফলাইন', 'Server Offline'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _serverOnline ? AdminColors.emerald : Colors.redAccent), overflow: TextOverflow.ellipsis))]),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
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
                    decoration: BoxDecoration(color: (_notifPermGranted ? AdminColors.gold : Colors.orange).withAlpha(32), borderRadius: BorderRadius.circular(12), border: Border.all(color: _notifPermGranted ? AdminColors.gold : Colors.orange)),
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(_notifPermGranted ? Icons.notifications_active_rounded : Icons.notifications_off_rounded, color: _notifPermGranted ? AdminColors.gold : Colors.orange, size: 18), const SizedBox(width: 6), Flexible(child: Text(_notifPermGranted ? widget.state.t('অফলাইন অ্যালার্ট চালু', 'Offline Alerts On') : widget.state.t('অনুমতি দিন', 'Enable Alerts'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _notifPermGranted ? AdminColors.gold : Colors.orange), overflow: TextOverflow.ellipsis))]),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            childAspectRatio: 1.75,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            children: [
              _statCard(widget.state.t('আজকের ব্যালেন্স অ্যাড', 'Today Balance Add'), widget.state.bdt(_dash['todayReceiveMinor'] ?? 0), const Color(0xFF0E49B5)),
              _statCard(widget.state.t('আজকের সাকসেস অর্ডার', 'Today Success Orders'), '${toIntSafe(_dash['todayOrdersCount'])} (${widget.state.bdt(_dash['todayOrdersMinor'] ?? 0)})', const Color(0xFF0EA66C)),
              InkWell(onTap: () => setState(() => _tab = 2), child: _statCard(widget.state.t('পেন্ডিং রিকোয়েস্ট', 'Pending Requests'), '$_pendingBadge', _pendingBadge > 0 ? Colors.redAccent : Colors.orange)),
              _statCard(widget.state.t('মোট ইউজার', 'Total Users'), '${toIntSafe(_dash['totalUsers'])}', const Color(0xFF4F46E5)),
            ],
          ),
          const SizedBox(height: 10),
          // TOTAL MINUS DUE SUMMARY CARD (Tapping jumps to Users -> Minus Filter!)
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => setState(() { _usersInitialFilter = 'MINUS'; _tab = 1; }),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(color: Colors.redAccent.withAlpha(32), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.redAccent)),
              child: Row(
                children: [
                  const Icon(Icons.money_off_csred_rounded, color: Colors.redAccent, size: 22),
                  const SizedBox(width: 10),
                  Expanded(child: Text('${widget.state.t("মোট বাকি (মাইনাস ব্যালেন্স)", "Total Minus Due")}: -${widget.state.bdt(totalMinusDue)} ($minusCount জন ইউজার)', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13))),
                  const Icon(Icons.chevron_right_rounded, color: Colors.redAccent),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(color: (balanced ? AdminColors.emerald : Colors.red).withAlpha(28), borderRadius: BorderRadius.circular(12), border: Border.all(color: balanced ? AdminColors.emerald : Colors.red)),
            child: Row(children: [Icon(balanced ? Icons.verified_rounded : Icons.warning_rounded, color: balanced ? AdminColors.emerald : Colors.red, size: 19), const SizedBox(width: 8), Expanded(child: Text(balanced ? 'Double-Entry Ledger: BALANCED (Debit = Credit)' : 'Ledger Imbalance Detected!', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: balanced ? AdminColors.emerald : Colors.red)))]),
          ),
          const SizedBox(height: 14),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, childAspectRatio: 1.28, crossAxisSpacing: 12, mainAxisSpacing: 12),
            itemCount: modules.length,
            itemBuilder: (_, i) {
              final m = modules[i];
              final col = m['color'] as Color;
              return InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () async { await Navigator.push(context, MaterialPageRoute(builder: (_) => m['page'] as Widget)); _loadDashboard(); },
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: AdminColors.cardBg(context), borderRadius: BorderRadius.circular(18), border: Border.all(color: AdminColors.cardBorder(context, col), width: 1.3), boxShadow: [BoxShadow(color: Colors.black.withAlpha(24), blurRadius: 10, offset: const Offset(0, 4))]),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: col.withAlpha(32), shape: BoxShape.circle), child: Icon(m['icon'] as IconData, color: col, size: 28)), const SizedBox(height: 10), Text(m['title'] as String, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5))]),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _statCard(String title, String val, Color c) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(gradient: LinearGradient(colors: [c, c.withAlpha(190)]), borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: c.withAlpha(75), blurRadius: 10, offset: const Offset(0, 4))]),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [Text(title, style: const TextStyle(color: Colors.white70, fontSize: 11.5, fontWeight: FontWeight.w600)), const SizedBox(height: 6), FittedBox(child: Text(val, style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900)))]),
      );
}
