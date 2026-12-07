import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/api_service.dart';
import '../core/app_state.dart';
import '../widgets/animated_logo.dart';
import '../widgets/in_app_update_dialog.dart';
import '../widgets/notice_popup.dart';
import 'recharge_mbanking_screens.dart';
import 'offer_shop_screens.dart';
import 'wallet_menu_screens.dart';

class HomeShell extends StatefulWidget {
  final ApiService api;
  final AppState state;
  final VoidCallback onLogout;
  const HomeShell({super.key, required this.api, required this.state, required this.onLogout});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  int _tab = 0;
  bool _showBalance = false;
  bool _loading = true;
  Timer? _hideTimer;
  Timer? _notifTimer;
  DateTime? _lastBackPress;

  @override
  void initState() {
    super.initState();
    _initNotifications();
    _refresh();
    _maybeShowFirstTimeGuide();
    _notifTimer = Timer.periodic(const Duration(seconds: 8), (_) => _pollUserAlerts());
  }

  Future<void> _initNotifications() async {
    await NativeNotifier.requestPermission();
    if (widget.api.token.isNotEmpty) {
      await NativeNotifier.startBackgroundService(ApiService.baseUrl, widget.api.token);
    }
  }

  Future<void> _maybeShowFirstTimeGuide() async {
    final sp = await SharedPreferences.getInstance();
    final seen = sp.getBool('ab_guide_seen_v4') ?? false;
    if (!seen && mounted) {
      await sp.setBool('ab_guide_seen_v4', true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showDialog(context: context, barrierDismissible: false, builder: (_) => OnboardingGuideDialog(state: widget.state));
      });
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _notifTimer?.cancel();
    super.dispose();
  }

  Future<void> _pollUserAlerts() async {
    try {
      final alerts = await widget.api.pollNotifications();
      if (alerts.isNotEmpty) {
        for (final a in alerts) {
          await NativeNotifier.show(a['title']?.toString() ?? widget.state.appName, a['body']?.toString() ?? '');
        }
        SystemSound.play(SystemSoundType.alert);
        HapticFeedback.mediumImpact();
        _refresh();
      }
    } catch (_) {}
  }

  Future<void> _refresh() async {
    try {
      final results = await Future.wait([widget.api.getWalletSummary(), widget.api.getPublicConfig(), widget.api.getNotices()]);
      widget.state.updateDashboard(results[0] as Map<String, dynamic>, results[1] as Map<String, dynamic>, results[2] as List<dynamic>);
      if (!widget.state.noticeShownThisSession && widget.state.notices.isNotEmpty && mounted) {
        widget.state.noticeShownThisSession = true;
        final sp = await SharedPreferences.getInstance();
        if (sp.getBool('ab_guide_seen_v4') == true) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) showDialog(context: context, builder: (_) => NoticePopupDialog(notices: widget.state.notices));
          });
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  void _openInAppUpdateDialog() {
    showDialog(context: context, barrierDismissible: false, builder: (_) => InAppUpdateDialog(api: widget.api, state: widget.state));
  }

  void _toggleBalanceReveal() {
    _hideTimer?.cancel();
    setState(() => _showBalance = !_showBalance);
    if (_showBalance) {
      _hideTimer = Timer(const Duration(seconds: 8), () { if (mounted) setState(() => _showBalance = false); });
    }
  }

  void _openHelplineSheet() {
    final h = widget.state.helpline;
    Future<void> go(String url) async { final u = Uri.tryParse(url); if (u != null) await launchUrl(u, mode: LaunchMode.externalApplication); }
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.withAlpha(110), borderRadius: BorderRadius.circular(4))),
            const SizedBox(height: 14),
            Text('${widget.state.appName} ${widget.state.t("হেল্পলাইন", "Helpline")}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            const SizedBox(height: 14),
            ListTile(leading: const CircleAvatar(backgroundColor: Color(0xFF25D366), child: Icon(Icons.chat_rounded, color: Colors.white)), title: const Text('WhatsApp Support', style: TextStyle(fontWeight: FontWeight.w700)), trailing: const Icon(Icons.chevron_right), onTap: () => go(h['whatsapp'] ?? 'https://wa.me/8801700000000')),
            ListTile(leading: const CircleAvatar(backgroundColor: Color(0xFF0088CC), child: Icon(Icons.send_rounded, color: Colors.white)), title: const Text('Telegram Channel', style: TextStyle(fontWeight: FontWeight.w700)), trailing: const Icon(Icons.chevron_right), onTap: () => go(h['telegram'] ?? 'https://t.me/abtelecom')),
            ListTile(leading: const CircleAvatar(backgroundColor: Color(0xFF1877F2), child: Icon(Icons.facebook_rounded, color: Colors.white)), title: const Text('Facebook Page', style: TextStyle(fontWeight: FontWeight.w700)), trailing: const Icon(Icons.chevron_right), onTap: () => go(h['facebook'] ?? 'https://facebook.com')),
            ListTile(leading: const CircleAvatar(backgroundColor: AppColors.primaryBlue, child: Icon(Icons.phone_in_talk_rounded, color: Colors.white)), title: Text('Call: ${h['phone'] ?? '+8801700000000'}', style: const TextStyle(fontWeight: FontWeight.w700)), trailing: const Icon(Icons.chevron_right), onTap: () => go('tel:${h['phone'] ?? '+8801700000000'}')),
          ],
        ),
      ),
    );
  }

  void _openRecharge() => Navigator.push(context, MaterialPageRoute(builder: (_) => RechargeFlowScreen(api: widget.api, state: widget.state, onSuccessRefresh: _refresh)));
  void _openMbanking() => Navigator.push(context, MaterialPageRoute(builder: (_) => MbankingFlowScreen(api: widget.api, state: widget.state, onSuccessRefresh: _refresh)));
  void _openOffer() => Navigator.push(context, MaterialPageRoute(builder: (_) => OfferOperatorsScreen(api: widget.api, state: widget.state, onSuccessRefresh: _refresh)));
  void _openShop() => Navigator.push(context, MaterialPageRoute(builder: (_) => MyShopScreen(api: widget.api, state: widget.state, onSuccessRefresh: _refresh)));

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_scaffoldKey.currentState?.isEndDrawerOpen == true) { Navigator.of(context).pop(); return; }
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
        key: _scaffoldKey,
        endDrawer: _buildMenuDrawer(),
        body: IndexedStack(index: _tab, children: [_buildHomeTab(), MbankingFlowScreen(api: widget.api, state: widget.state, onSuccessRefresh: _refresh, embeddedInTab: true), _buildServicesTab()]),
        bottomNavigationBar: _buildFloatingBottomBar(),
      ),
    );
  }

  Widget _buildFloatingBottomBar() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final items = [
      {'icon': Icons.home_rounded, 'label': widget.state.t('হোম', 'Home'), 'color': AppColors.primaryBlue},
      {'icon': Icons.account_balance_wallet_rounded, 'label': 'bKash', 'color': AppColors.bkashPink},
      {'icon': Icons.grid_view_rounded, 'label': widget.state.t('সার্ভিস', 'Services'), 'color': AppColors.emerald},
      {'icon': Icons.menu_rounded, 'label': widget.state.t('মেনু', 'Menu'), 'color': const Color(0xFF7C3AED)},
    ];

    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(14, 4, 14, 10),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0F1C36) : Colors.white,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: isDark ? Colors.white.withAlpha(35) : AppColors.primaryBlue.withAlpha(30), width: 1.2),
          boxShadow: [BoxShadow(color: isDark ? Colors.black.withAlpha(110) : AppColors.primaryBlue.withAlpha(32), blurRadius: 20, offset: const Offset(0, 8))],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: List.generate(items.length, (i) {
            final selected = _tab == i && i != 3;
            final col = items[i]['color'] as Color;
            return Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => i == 3 ? _scaffoldKey.currentState?.openEndDrawer() : setState(() => _tab = i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                  decoration: BoxDecoration(
                    gradient: selected ? LinearGradient(colors: [col, col.withAlpha(205)]) : null,
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: selected ? [BoxShadow(color: col.withAlpha(90), blurRadius: 10, offset: const Offset(0, 4))] : null,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(items[i]['icon'] as IconData, size: 21, color: selected ? Colors.white : (isDark ? Colors.white70 : Colors.blueGrey.shade600)),
                      if (selected) ...[
                        const SizedBox(width: 5),
                        Flexible(child: Text(items[i]['label'] as String, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800))),
                      ] else ...[
                        const SizedBox(width: 4),
                        Flexible(child: Text(items[i]['label'] as String, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: isDark ? Colors.white60 : Colors.blueGrey.shade600, fontSize: 11, fontWeight: FontWeight.w600))),
                      ],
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

  Widget _brandAvatar(double size) {
    final fallback = Image.asset('assets/images/app_icon.png', fit: BoxFit.contain);
    final url = widget.state.brandLogoUrl;
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(3.5),
      decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white, border: Border.all(color: Colors.white.withAlpha(210), width: 2.2), boxShadow: [BoxShadow(color: Colors.black.withAlpha(45), blurRadius: 10)]),
      child: ClipOval(child: url.isNotEmpty ? buildDynamicImage(url, fit: BoxFit.cover, fallback: fallback) : fallback),
    );
  }

  Widget _headerActionPill(IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(color: Colors.white.withAlpha(32), borderRadius: BorderRadius.circular(13), border: Border.all(color: Colors.white.withAlpha(55))),
        child: Icon(icon, color: Colors.white, size: 20),
      ),
    );
  }

  Widget _buildHomeTab() {
    final u = widget.state.user;
    final phone = u['phone']?.toString() ?? '01700000000';
    final name = u['fullName']?.toString() ?? 'AB User';
    final level = (u['membershipLevel']?.toString() ?? 'PREMIUM').toUpperCase();
    final coins = toIntSafe(u['coinBalance']);
    final balMinor = toIntSafe(u['balanceMinor']);
    final allowMinus = u['allowMinusBalance'] == true;
    final minusLimit = toIntSafe(u['minusLimitMinor']);
    final isNegative = balMinor < 0;
    final isPro = level == 'PRO';

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          // FLAGSHIP CURVED GRADIENT TOP HEADER + OVERLAPPING BALANCE CARD
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: double.infinity,
                padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 12, 16, 112),
                decoration: const BoxDecoration(
                  gradient: AppColors.headerGradient,
                  borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
                ),
                child: Row(
                  children: [
                    _brandAvatar(46),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
                          const SizedBox(height: 2),
                          Text('$phone • ${widget.state.appName}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white.withAlpha(205), fontSize: 12, fontWeight: FontWeight.w500)),
                        ],
                      ),
                    ),
                    _headerActionPill(Icons.search_rounded, () => Navigator.push(context, MaterialPageRoute(builder: (_) => HistoryScreen(api: widget.api, state: widget.state)))),
                    const SizedBox(width: 7),
                    _headerActionPill(Icons.headset_mic_rounded, _openHelplineSheet),
                    const SizedBox(width: 7),
                    _headerActionPill(Icons.notifications_active_rounded, () => Navigator.push(context, MaterialPageRoute(builder: (_) => NotificationsScreen(api: widget.api, state: widget.state)))),
                  ],
                ),
              ),
              // Floating Premium Metallic Balance Card
              Padding(
                padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 74, 16, 0),
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    gradient: isNegative ? AppColors.minusGradient : AppColors.balanceGradient,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: Colors.white.withAlpha(55), width: 1.2),
                    boxShadow: [BoxShadow(color: (isNegative ? Colors.red : AppColors.primaryBlue).withAlpha(90), blurRadius: 22, offset: const Offset(0, 10))],
                  ),
                  child: Stack(
                    children: [
                      Positioned(right: -28, top: -28, child: Container(width: 120, height: 120, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withAlpha(20)))),
                      Positioned(left: -24, bottom: -32, child: Container(width: 100, height: 100, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withAlpha(16)))),
                      Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: Colors.white.withAlpha(28), borderRadius: BorderRadius.circular(12)), child: Row(children: [const Icon(Icons.credit_card_rounded, color: Colors.white, size: 17), const SizedBox(width: 6), Text(widget.state.appName, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12))])),
                                Row(children: [
                                  InkWell(onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => WithdrawalScreen(api: widget.api, state: widget.state, onSuccessRefresh: _refresh))), borderRadius: BorderRadius.circular(20), child: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: Colors.amber.withAlpha(65), borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.amberAccent.withAlpha(170))), child: Row(children: [const Icon(Icons.monetization_on_rounded, color: Colors.amberAccent, size: 15), const SizedBox(width: 4), Text('$coins Coin', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11.5))]))),
                                  const SizedBox(width: 7),
                                  Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: Colors.white.withAlpha(35), borderRadius: BorderRadius.circular(20)), child: Row(children: [Icon(isPro ? Icons.diamond_rounded : Icons.workspace_premium_rounded, color: Colors.amberAccent, size: 15), const SizedBox(width: 4), Text(level, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11.5))])),
                                ]),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(isNegative ? widget.state.t('মাইনাস / বাকি ব্যালেন্স', 'Minus / Due Balance') : widget.state.t('মেইন ব্যালেন্স', 'Main Balance'), style: const TextStyle(color: Colors.white70, fontSize: 12.5, fontWeight: FontWeight.w600)),
                                    const SizedBox(height: 4),
                                    GestureDetector(
                                      onTap: _toggleBalanceReveal,
                                      child: Row(children: [
                                        Text(_showBalance ? widget.state.formatBdt(balMinor) : '৳ ••••', style: TextStyle(color: isNegative ? Colors.amberAccent : Colors.white, fontSize: 27, fontWeight: FontWeight.w900, letterSpacing: 0.5)),
                                        const SizedBox(width: 8),
                                        Container(padding: const EdgeInsets.all(5), decoration: BoxDecoration(color: Colors.white.withAlpha(32), shape: BoxShape.circle), child: Icon(_showBalance ? Icons.visibility_off_rounded : Icons.visibility_rounded, color: Colors.white, size: 17)),
                                      ]),
                                    ),
                                  ],
                                ),
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppColors.primaryBlue, elevation: 4, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)), padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11)),
                                  icon: const Icon(Icons.add_circle_rounded, size: 18),
                                  label: Text(widget.state.t('অ্যাড ব্যালেন্স', 'Add Balance'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5)),
                                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AddBalanceScreen(api: widget.api, state: widget.state, onSuccessRefresh: _refresh))),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                InkWell(
                                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TransferScreen(api: widget.api, state: widget.state, onSuccessRefresh: _refresh))),
                                  borderRadius: BorderRadius.circular(14),
                                  child: Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), decoration: BoxDecoration(color: Colors.white.withAlpha(36), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white.withAlpha(65))), child: Row(children: [const Icon(Icons.send_rounded, color: Colors.white, size: 16), const SizedBox(width: 6), Text(widget.state.t('ট্রান্সফার', 'Transfer'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5))])),
                                ),
                                if (allowMinus)
                                  Container(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6), decoration: BoxDecoration(color: Colors.black.withAlpha(80), borderRadius: BorderRadius.circular(12)), child: Text(minusLimit > 0 ? '${widget.state.t("বাকি লিমিট", "Due Limit")}: ${widget.state.formatBdt(minusLimit)}' : widget.state.t('বাকি সুবিধা চালু', 'Credit Active'), style: const TextStyle(color: Colors.amberAccent, fontSize: 11.5, fontWeight: FontWeight.w800)))
                                else
                                  Text('Secure Wallet • BDT', style: TextStyle(color: Colors.white.withAlpha(200), fontSize: 12, fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          // QUICK LINK RADIANT GRADIENT FOLDERS
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 22, 16, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.state.maintenanceMode)
                  Container(
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(color: Colors.orange.withAlpha(32), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.orange, width: 1.3)),
                    child: Row(children: [const Icon(Icons.engineering_rounded, color: Colors.orange, size: 24), const SizedBox(width: 10), Expanded(child: Text(widget.state.maintenanceMessage.isNotEmpty ? widget.state.maintenanceMessage : widget.state.t('মেইনটেন্যান্স মোড চালু আছে। সাময়িকভাবে নতুন অর্ডার বন্ধ।', 'Maintenance Mode active.'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: Colors.deepOrange)))]),
                  ),
                Text(widget.state.t('কুইক লিংক', 'Quick Services'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _quickCard(widget.state.t('রিচার্জ', 'Recharge'), Icons.phone_android_rounded, const [Color(0xFF1D4ED8), Color(0xFF38BDF8)], _openRecharge),
                    const SizedBox(width: 10),
                    _quickCard(widget.state.t('বিকাশ/নগদ', 'bKash/Nagad'), Icons.account_balance_wallet_rounded, const [Color(0xFFE2136E), Color(0xFFFF6B35)], _openMbanking),
                    const SizedBox(width: 10),
                    _quickCard(widget.state.t('অফার', 'Offer'), Icons.local_offer_rounded, const [Color(0xFFEA580C), Color(0xFFFACC15)], _openOffer),
                    const SizedBox(width: 10),
                    _quickCard(widget.state.t('মাই শপ', 'My Shop'), Icons.storefront_rounded, const [Color(0xFF059669), Color(0xFF34D399)], _openShop),
                  ],
                ),
                const SizedBox(height: 22),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(widget.state.t('সাম্প্রতিক লেনদেন', 'Recent History'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                    TextButton.icon(
                      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => HistoryScreen(api: widget.api, state: widget.state))),
                      icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                      label: Text(widget.state.t('সব দেখুন', 'See All'), style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
                if (_loading)
                  const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
                else if (widget.state.recentHistory.isEmpty)
                  Container(padding: const EdgeInsets.all(26), decoration: BoxDecoration(color: AppColors.cardBg(context), borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.cardBorder(context))), child: Center(child: Text(widget.state.t('এখনো কোনো লেনদেন হয়নি', 'No recent history yet'))))
                else
                  ...widget.state.recentHistory.take(8).map((item) => HistoryTileCard(item: Map<String, dynamic>.from(item), state: widget.state)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _quickCard(String title, IconData icon, List<Color> colors, VoidCallback onTap) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
          decoration: BoxDecoration(
            color: AppColors.cardBg(context),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.cardBorder(context, colors.first), width: 1.3),
            boxShadow: [BoxShadow(color: colors.first.withAlpha(26), blurRadius: 12, offset: const Offset(0, 5))],
          ),
          child: Column(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
                  borderRadius: BorderRadius.circular(15),
                  boxShadow: [BoxShadow(color: colors.first.withAlpha(85), blurRadius: 10, offset: const Offset(0, 4))],
                ),
                child: Icon(icon, color: Colors.white, size: 24),
              ),
              const SizedBox(height: 9),
              Text(title, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildServicesTab() {
    Map<String, dynamic>? customSlot;
    for (final s in widget.state.services) { if (s['code'] == 'custom_slot') customSlot = Map<String, dynamic>.from(s); }
    final customTitle = customSlot?['title']?.toString() ?? 'Coming Soon';
    final customActive = customSlot?['is_active'] == true;

    final folders = [
      {'title': widget.state.t('মোবাইল রিচার্জ', 'Mobile Recharge'), 'sub': 'GP • Robi • BL • Airtel', 'icon': Icons.phone_android_rounded, 'colors': const [Color(0xFF1D4ED8), Color(0xFF38BDF8)], 'tap': _openRecharge},
      {'title': widget.state.t('বিকাশ / নগদ', 'bKash / Nagad'), 'sub': 'Send Money • Cash In', 'icon': Icons.account_balance_wallet_rounded, 'colors': const [Color(0xFFE2136E), Color(0xFFFF6B35)], 'tap': _openMbanking},
      {'title': widget.state.t('অফার', 'Offer'), 'sub': 'Minutes • Internet • Bundle', 'icon': Icons.local_offer_rounded, 'colors': const [Color(0xFFEA580C), Color(0xFFFACC15)], 'tap': _openOffer},
      {'title': widget.state.t('মাই শপ', 'My Shop'), 'sub': 'Products & Digital Store', 'icon': Icons.storefront_rounded, 'colors': const [Color(0xFF059669), Color(0xFF34D399)], 'tap': _openShop},
      {'title': widget.state.t('ব্যালেন্স অ্যাড', 'Add Balance'), 'sub': 'bKash • Nagad Instant', 'icon': Icons.add_card_rounded, 'colors': const [Color(0xFF6D28D9), Color(0xFFA855F7)], 'tap': () => Navigator.push(context, MaterialPageRoute(builder: (_) => AddBalanceScreen(api: widget.api, state: widget.state, onSuccessRefresh: _refresh)))},
      {'title': customActive ? customTitle : widget.state.t('ভবিষ্যৎ সার্ভিস', 'Future Service'), 'sub': customActive ? 'Active Service' : widget.state.t('খালি স্লট', 'Reserved slot'), 'icon': customActive ? Icons.star_rounded : Icons.add_box_outlined, 'colors': const [Color(0xFF475569), Color(0xFF94A3B8)], 'tap': () { ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(customActive ? '$customTitle চালু আছে!' : widget.state.t('এই স্লটটি আপনার ভবিষ্যতের নতুন সার্ভিসের জন্য সংরক্ষিত।', 'Reserved slot for future service.')))); }},
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.state.t('সকল সার্ভিস', 'All Services'), style: const TextStyle(fontWeight: FontWeight.w900)),
        flexibleSpace: Container(decoration: const BoxDecoration(gradient: AppColors.headerGradient)),
        foregroundColor: Colors.white,
      ),
      body: GridView.builder(
        padding: const EdgeInsets.all(16),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, childAspectRatio: 1.02, crossAxisSpacing: 14, mainAxisSpacing: 14),
        itemCount: folders.length,
        itemBuilder: (_, i) {
          final f = folders[i];
          final colors = f['colors'] as List<Color>;
          return InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: f['tap'] as VoidCallback,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.cardBg(context),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: AppColors.cardBorder(context, colors.first), width: 1.3),
                boxShadow: [BoxShadow(color: colors.first.withAlpha(24), blurRadius: 14, offset: const Offset(0, 6))],
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [BoxShadow(color: colors.first.withAlpha(85), blurRadius: 12, offset: const Offset(0, 5))],
                    ),
                    child: Icon(f['icon'] as IconData, color: Colors.white, size: 30),
                  ),
                  const SizedBox(height: 12),
                  Text(f['title'] as String, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5)),
                  const SizedBox(height: 4),
                  Text(f['sub'] as String, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildMenuDrawer() {
    final u = widget.state.user;
    final phone = u['phone']?.toString() ?? '';
    final coins = toIntSafe(u['coinBalance']);
    final deviceLock = u['deviceLock'] == true;
    final twoStep = u['twoStep'] == true;

    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(20, 52, 20, 22),
            decoration: const BoxDecoration(gradient: AppColors.headerGradient),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _brandAvatar(60),
                const SizedBox(height: 12),
                Text(phone, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
                const SizedBox(height: 8),
                Row(children: [
                  const Icon(Icons.monetization_on_rounded, color: Colors.amberAccent, size: 22),
                  const SizedBox(width: 6),
                  Text('$coins', style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                  const SizedBox(width: 12),
                  OutlinedButton(style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4), minimumSize: Size.zero), onPressed: () { Navigator.pop(context); Navigator.push(context, MaterialPageRoute(builder: (_) => WithdrawalScreen(api: widget.api, state: widget.state, onSuccessRefresh: _refresh))); }, child: const Text('Withdrawal', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700))),
                ]),
              ],
            ),
          ),
          ListTile(leading: const Icon(Icons.home_rounded, color: AppColors.primaryBlue), title: Text(widget.state.t('হোম', 'Home')), onTap: () { Navigator.pop(context); setState(() => _tab = 0); }),
          ListTile(leading: const Icon(Icons.history_rounded, color: AppColors.primaryBlue), title: Text(widget.state.t('হিস্টরি', 'History')), onTap: () { Navigator.pop(context); Navigator.push(context, MaterialPageRoute(builder: (_) => HistoryScreen(api: widget.api, state: widget.state))); }),
          ListTile(leading: const Icon(Icons.shopping_bag_rounded, color: AppColors.emerald), title: Text(widget.state.t('মাই শপ হিস্টরি', 'My shop History')), onTap: () { Navigator.pop(context); Navigator.push(context, MaterialPageRoute(builder: (_) => HistoryScreen(api: widget.api, state: widget.state, shopOnly: true))); }),
          ListTile(leading: const Icon(Icons.workspace_premium_rounded, color: Colors.amber), title: Text(widget.state.t('মেম্বারশিপ (Premium / Pro)', 'Membership')), onTap: () { Navigator.pop(context); Navigator.push(context, MaterialPageRoute(builder: (_) => MembershipScreen(api: widget.api, state: widget.state, onSuccessRefresh: _refresh))); }),
          ListTile(leading: const Icon(Icons.notifications_rounded, color: AppColors.primaryBlue), title: Text(widget.state.t('নোটিফিকেশন', 'Notification')), onTap: () { Navigator.pop(context); Navigator.push(context, MaterialPageRoute(builder: (_) => NotificationsScreen(api: widget.api, state: widget.state))); }),
          ListTile(leading: const Icon(Icons.help_outline_rounded, color: Colors.teal), title: Text(widget.state.t('অ্যাপ ব্যবহারের নিয়ম (গাইড)', 'How to Use App (Guide)')), onTap: () { Navigator.pop(context); showDialog(context: context, builder: (_) => OnboardingGuideDialog(state: widget.state)); }),
          ListTile(leading: const Icon(Icons.phone_android_rounded, color: AppColors.primaryBlue), title: Text(widget.state.t('আমার ডিভাইস', 'My Device')), onTap: () { Navigator.pop(context); Navigator.push(context, MaterialPageRoute(builder: (_) => DevicesScreen(api: widget.api, state: widget.state))); }),
          SwitchListTile(secondary: const Icon(Icons.phonelink_lock_rounded, color: AppColors.primaryBlue), title: Text(widget.state.t('ডিভাইস লক', 'Device lock')), value: deviceLock, onChanged: (v) async { await widget.api.updateSecurity(deviceLock: v); _refresh(); }),
          SwitchListTile(secondary: const Icon(Icons.verified_user_rounded, color: AppColors.primaryBlue), title: Text(widget.state.t('টু-স্টেপ ভেরিফিকেশন', 'Two Step')), value: twoStep, onChanged: (v) async { await widget.api.updateSecurity(twoStep: v); _refresh(); }),
          ListTile(leading: const Icon(Icons.key_rounded, color: AppColors.primaryBlue), title: Text(widget.state.t('পিন পরিবর্তন', 'Change Pin')), onTap: () { Navigator.pop(context); Navigator.push(context, MaterialPageRoute(builder: (_) => ChangePinScreen(api: widget.api, state: widget.state))); }),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.system_update_rounded, color: AppColors.emerald),
            title: Text('${widget.state.t("অ্যাপ আপডেট চেক করুন", "Check for Update")} (v$kAppVersion)', style: const TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text(widget.state.t('সরাসরি অ্যাপের ভেতরেই ডাউনলোড ও ইনস্টল', 'Direct in-app APK download & install'), style: const TextStyle(fontSize: 11.5)),
            onTap: () { Navigator.pop(context); _openInAppUpdateDialog(); },
          ),
          ListTile(leading: const Icon(Icons.language_rounded, color: AppColors.emerald), title: Text(widget.state.isBangla ? 'ভাষা: বাংলা (Switch to EN)' : 'Language: English (বাংলায় দেখুন)'), onTap: () => widget.state.toggleLanguage()),
          ListTile(leading: Icon(widget.state.themeMode == ThemeMode.dark ? Icons.light_mode_rounded : Icons.dark_mode_rounded, color: Colors.indigo), title: Text(widget.state.themeMode == ThemeMode.dark ? 'Light Mode' : 'Dark Mode'), onTap: () => widget.state.toggleTheme()),
          ListTile(
            leading: const Icon(Icons.phonelink_erase_rounded, color: Colors.deepOrange),
            title: Text(widget.state.t('সব ডিভাইস থেকে লগআউট', 'Logout All Devices'), style: const TextStyle(color: Colors.deepOrange, fontWeight: FontWeight.w700)),
            onTap: () async {
              Navigator.pop(context);
              try {
                await NativeNotifier.stopBackgroundService();
                final msg = await widget.api.logoutAllDevices();
                widget.state.noticeShownThisSession = false;
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
                widget.onLogout();
              } catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.api.extractError(e)), backgroundColor: Colors.red));
              }
            },
          ),
          ListTile(leading: const Icon(Icons.logout_rounded, color: Colors.redAccent), title: Text(widget.state.t('লগআউট', 'Logout'), style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w800)), onTap: () async { Navigator.pop(context); await NativeNotifier.stopBackgroundService(); await widget.api.logout(); widget.state.noticeShownThisSession = false; widget.onLogout(); }),
        ],
      ),
    );
  }
}
