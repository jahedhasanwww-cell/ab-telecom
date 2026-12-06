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
  const AdminShell({super.key, required this.api, required this.state, required this.onLogout});

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  int _tab = 0; // 0: Dashboard, 1: Users/Add User, 2: Pending/History, 3: Settings
  Map<String, dynamic> _dash = {};
  int _pendingBadge = 0;
  String _lastAlertId = '';
  String? _liveBannerText;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _loadDashboard();
    // Layer 1 Zero-Miss Smart Auto-Polling (every 6 seconds)
    _pollTimer = Timer.periodic(const Duration(seconds: 6), (_) => _pollLiveAlerts());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadDashboard() async {
    try {
      final d = await widget.api.getDashboard();
      if (mounted) {
        setState(() {
          _dash = d;
          _pendingBadge = (d['pendingCount'] as num?)?.toInt() ?? 0;
        });
      }
    } catch (_) {}
  }

  Future<void> _pollLiveAlerts() async {
    try {
      final res = await widget.api.getPendingAlertSummary();
      final total = (res['totalPending'] as num?)?.toInt() ?? 0;
      final latestId = res['latestId']?.toString() ?? '';
      final latestSummary = res['latestSummary']?.toString() ?? '';

      if (mounted) {
        final isBrandNew = latestId.isNotEmpty && latestId != _lastAlertId && (_lastAlertId.isNotEmpty || total > _pendingBadge);
        if (isBrandNew) {
          // Trigger immediate audio + vibration alert so Admin never misses a request!
          SystemSound.play(SystemSoundType.alert);
          HapticFeedback.heavyImpact();
          setState(() => _liveBannerText = latestSummary);
        }
        setState(() {
          _pendingBadge = total;
          if (latestId.isNotEmpty) _lastAlertId = latestId;
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AdminColors.navy,
        foregroundColor: Colors.white,
        title: Row(
          children: [
            ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.asset('assets/images/app_icon.png', width: 32, height: 32)),
            const SizedBox(width: 10),
            const Text('AB Telecom Admin', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
          ],
        ),
        actions: [
          Stack(
            children: [
              IconButton(
                icon: const Icon(Icons.notifications_active_rounded, color: AdminColors.gold),
                onPressed: () {
                  setState(() { _liveBannerText = null; _tab = 2; });
                },
              ),
              if (_pendingBadge > 0)
                Positioned(
                  right: 6,
                  top: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: Colors.redAccent, borderRadius: BorderRadius.circular(12)),
                    child: Text('$_pendingBadge', style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w900)),
                  ),
                ),
            ],
          ),
          IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: () { _loadDashboard(); _pollLiveAlerts(); }),
        ],
      ),
      body: Column(
        children: [
          // Clickable Live Zero-Miss Incoming Request Banner
          if (_liveBannerText != null)
            Material(
              color: Colors.redAccent,
              child: InkWell(
                onTap: () => setState(() { _liveBannerText = null; _tab = 2; }),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    children: [
                      const Icon(Icons.bolt_rounded, color: Colors.amberAccent),
                      const SizedBox(width: 8),
                      Expanded(child: Text('নতুন রিকোয়েস্ট! $_liveBannerText', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5))),
                      IconButton(icon: const Icon(Icons.close, color: Colors.white, size: 18), onPressed: () => setState(() => _liveBannerText = null)),
                    ],
                  ),
                ),
              ),
            ),
          Expanded(
            child: IndexedStack(
              index: _tab,
              children: [
                _buildDashboardTab(),
                UsersManagerTab(api: widget.api, state: widget.state),
                OrdersManagerScreen(api: widget.api, state: widget.state, initialStatus: 'PENDING', embedded: true),
                AdminSettingsTab(api: widget.api, state: widget.state, onLogout: widget.onLogout),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) {
          setState(() => _tab = i);
          if (i == 0) _loadDashboard();
        },
        destinations: [
          NavigationDestination(icon: const Icon(Icons.dashboard_outlined), selectedIcon: const Icon(Icons.dashboard_rounded, color: AdminColors.gold), label: widget.state.t('ড্যাশবোর্ড', 'Dashboard')),
          NavigationDestination(icon: const Icon(Icons.people_outline), selectedIcon: const Icon(Icons.people_rounded, color: AdminColors.gold), label: widget.state.t('ইউজার', 'Users')),
          NavigationDestination(
            icon: Badge(isLabelVisible: _pendingBadge > 0, label: Text('$_pendingBadge'), child: const Icon(Icons.pending_actions_outlined)),
            selectedIcon: Badge(isLabelVisible: _pendingBadge > 0, label: Text('$_pendingBadge'), child: const Icon(Icons.pending_actions_rounded, color: AdminColors.gold)),
            label: widget.state.t('পেন্ডিং', 'Pending'),
          ),
          NavigationDestination(icon: const Icon(Icons.settings_outlined), selectedIcon: const Icon(Icons.settings_rounded, color: AdminColors.gold), label: widget.state.t('সেটিংস', 'Settings')),
        ],
      ),
    );
  }

  Widget _buildDashboardTab() {
    final balanced = _dash['ledgerBalanced'] != false;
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
          // Top 4 Live Stat Cards
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            childAspectRatio: 1.85,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            children: [
              _statCard(widget.state.t('আজকের রিসিভ', 'Today Receive'), widget.state.bdt(_dash['todayReceiveMinor'] ?? 0), const Color(0xFF0E49B5)),
              _statCard(widget.state.t('আজকের অর্ডার', 'Today Orders'), '${_dash['todayOrdersCount'] ?? 0} (${widget.state.bdt(_dash['todayOrdersMinor'] ?? 0)})', const Color(0xFF0EA66C)),
              InkWell(
                onTap: () => setState(() => _tab = 2),
                child: _statCard(widget.state.t('পেন্ডিং রিকোয়েস্ট', 'Pending Requests'), '$_pendingBadge', _pendingBadge > 0 ? Colors.redAccent : Colors.orange),
              ),
              _statCard(widget.state.t('মোট ইউজার', 'Total Users'), '${_dash['totalUsers'] ?? 0}', const Color(0xFF4F46E5)),
            ],
          ),
          const SizedBox(height: 10),
          // Double-Entry Ledger Integrity Pill
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(color: (balanced ? AdminColors.emerald : Colors.red).withAlpha(28), borderRadius: BorderRadius.circular(12), border: Border.all(color: balanced ? AdminColors.emerald : Colors.red)),
            child: Row(
              children: [
                Icon(balanced ? Icons.verified_rounded : Icons.warning_rounded, color: balanced ? AdminColors.emerald : Colors.red, size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text(balanced ? 'Double-Entry Ledger: BALANCED (Debit = Credit)' : 'Ledger Imbalance Detected!', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: balanced ? AdminColors.emerald : Colors.red))),
              ],
            ),
          ),
          const SizedBox(height: 16),
          // 8 Focused Executive Grid Modules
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
                onTap: () async {
                  await Navigator.push(context, MaterialPageRoute(builder: (_) => m['page'] as Widget));
                  _loadDashboard();
                },
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: col.withAlpha(75)),
                    boxShadow: [BoxShadow(color: Colors.black.withAlpha(24), blurRadius: 10, offset: const Offset(0, 4))],
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: col.withAlpha(32), shape: BoxShape.circle), child: Icon(m['icon'] as IconData, color: col, size: 28)),
                      const SizedBox(height: 10),
                      Text(m['title'] as String, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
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

  Widget _statCard(String title, String val, Color c) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [c, c.withAlpha(190)]),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: c.withAlpha(75), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(title, style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          FittedBox(child: Text(val, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900))),
        ],
      ),
    );
  }
}
