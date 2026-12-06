import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/api_service.dart';
import '../core/app_state.dart';
import '../widgets/animated_logo.dart';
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

  Future<void> _checkAppUpdate() async {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.state.t('আপডেট চেক করা হচ্ছে...', 'Checking for updates...')), duration: const Duration(seconds: 1)));
    final upd = widget.state.appUpdate;
    String apkUrl = upd['userApkUrl']?.toString().trim() ?? '';
    String latestVer = upd['latestVersion']?.toString().trim() ?? kAppVersion;
    final gh = await widget.api.checkGithubRelease();
    if (gh != null) {
      final tag = (gh['tag_name']?.toString() ?? '').replaceAll('v', '');
      if (tag.isNotEmpty) latestVer = tag;
      if (apkUrl.isEmpty && gh['assets'] is List) {
        for (final a in gh['assets']) {
          final name = a['name']?.toString().toLowerCase() ?? '';
          if (name.contains('user') && name.endsWith('.apk')) {
            apkUrl = a['browser_download_url']?.toString() ?? '';
            break;
          }
        }
      }
      if (apkUrl.isEmpty) apkUrl = gh['html_url']?.toString() ?? '';
    }
    if (!mounted) return;
    final hasUpdate = latestVer != kAppVersion && apkUrl.isNotEmpty;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(hasUpdate ? widget.state.t('নতুন আপডেট পাওয়া গেছে!', 'New Update Available!') : widget.state.t('আপনি সর্বশেষ ভার্সনে আছেন', 'Up to Date')),
        content: Text(hasUpdate ? 'Current: v$kAppVersion → New: v$latestVer\n${upd['releaseNotes'] ?? 'নতুন ভার্সন ডাউনলোড করে সরাসরি আপডেট করুন।'}' : 'আপনার অ্যাপটি সর্বশেষ ভার্সন (v$kAppVersion)-এ আছে।'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          if (hasUpdate) ElevatedButton(onPressed: () async { Navigator.pop(ctx); final u = Uri.tryParse(apkUrl); if (u != null) await launchUrl(u, mode: LaunchMode.externalApplication); }, child: const Text('Download Update')),
        ],
      ),
    );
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
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('${widget.state.appName} ${widget.state.t("হেল্পলাইন", "Helpline")}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            ListTile(leading: const Icon(Icons.chat_rounded, color: Color(0xFF25D366)), title: const Text('WhatsApp Support'), onTap: () => go(h['whatsapp'] ?? 'https://wa.me/8801700000000')),
            ListTile(leading: const Icon(Icons.send_rounded, color: Color(0xFF0088CC)), title: const Text('Telegram Channel'), onTap: () => go(h['telegram'] ?? 'https://t.me/abtelecom')),
            ListTile(leading: const Icon(Icons.facebook_rounded, color: Color(0xFF1877F2)), title: const Text('Facebook Page'), onTap: () => go(h['facebook'] ?? 'https://facebook.com')),
            ListTile(leading: const Icon(Icons.phone_in_talk_rounded, color: AppColors.primaryBlue), title: Text('Call: ${h['phone'] ?? '+8801700000000'}'), onTap: () => go('tel:${h['phone'] ?? '+8801700000000'}')),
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
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => i == 3 ? _scaffoldKey.currentState?.openEndDrawer() : setState(() => _tab = i),
          destinations: [
            NavigationDestination(icon: const Icon(Icons.home_outlined), selectedIcon: const Icon(Icons.home_rounded, color: AppColors.primaryBlue), label: widget.state.t('হোম', 'Home')),
            NavigationDestination(icon: const Icon(Icons.account_balance_wallet_outlined), selectedIcon: const Icon(Icons.account_balance_wallet_rounded, color: AppColors.bkashPink), label: 'bKash'),
            NavigationDestination(icon: const Icon(Icons.grid_view_outlined), selectedIcon: const Icon(Icons.grid_view_rounded, color: AppColors.emerald), label: widget.state.t('সার্ভিস', 'Services')),
            NavigationDestination(icon: const Icon(Icons.menu_rounded), selectedIcon: const Icon(Icons.menu_open_rounded, color: AppColors.primaryBlue), label: widget.state.t('মেনু', 'Menu')),
          ],
        ),
      ),
    );
  }

  Widget _brandAvatar(double size) {
    final fallback = Image.asset('assets/images/app_icon.png', fit: BoxFit.contain);
    final url = widget.state.brandLogoUrl;
    return Container(width: size, height: size, padding: const EdgeInsets.all(4), decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white, border: Border.all(color: AppColors.primaryBlue.withAlpha(90), width: 1.8)), child: ClipOval(child: url.isNotEmpty ? buildDynamicImage(url, fit: BoxFit.cover, fallback: fallback) : fallback));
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

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          children: [
            Row(
              children: [
                _brandAvatar(46),
                const SizedBox(width: 10),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(phone, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)), Text('$name • ${widget.state.appName}', style: TextStyle(fontSize: 12, color: Colors.grey.shade500), overflow: TextOverflow.ellipsis)])),
                IconButton(icon: const Icon(Icons.search_rounded, color: AppColors.primaryBlue), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => HistoryScreen(api: widget.api, state: widget.state)))),
                IconButton(icon: const Icon(Icons.headset_mic_rounded, color: AppColors.primaryBlue), onPressed: _openHelplineSheet),
                IconButton(icon: const Icon(Icons.notifications_active_rounded, color: AppColors.primaryBlue), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => NotificationsScreen(api: widget.api, state: widget.state)))),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: isNegative ? [const Color(0xFF5D0E1B), const Color(0xFFB71C1C), const Color(0xFF1A237E)] : [AppColors.deepNavy, AppColors.primaryBlue, AppColors.emerald]),
                borderRadius: BorderRadius.circular(22),
                boxShadow: [BoxShadow(color: AppColors.primaryBlue.withAlpha(75), blurRadius: 18, offset: const Offset(0, 8))],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Icon(Icons.credit_card_rounded, color: Colors.white, size: 28),
                      Row(children: [
                        InkWell(onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => WithdrawalScreen(api: widget.api, state: widget.state, onSuccessRefresh: _refresh))), borderRadius: BorderRadius.circular(20), child: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: Colors.amber.withAlpha(55), borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.amberAccent.withAlpha(140))), child: Row(children: [const Icon(Icons.monetization_on_rounded, color: Colors.amberAccent, size: 15), const SizedBox(width: 4), Text('$coins Coin', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11.5))]))),
                        const SizedBox(width: 8),
                        Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: Colors.white.withAlpha(38), borderRadius: BorderRadius.circular(20)), child: Row(children: [Icon(isPro ? Icons.diamond_rounded : Icons.workspace_premium_rounded, color: Colors.amberAccent, size: 15), const SizedBox(width: 4), Text(level, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11.5))])),
                      ]),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(isNegative ? widget.state.t('মাইনাস / বাকি ব্যালেন্স', 'Minus / Due Balance') : widget.state.t('মেইন ব্যালেন্স', 'Main balance'), style: const TextStyle(color: Colors.white70, fontSize: 13)),
                          const SizedBox(height: 4),
                          GestureDetector(onTap: _toggleBalanceReveal, child: Row(children: [Text(_showBalance ? widget.state.formatBdt(balMinor) : '৳ ***', style: TextStyle(color: isNegative ? Colors.amberAccent : Colors.white, fontSize: 25, fontWeight: FontWeight.w900)), const SizedBox(width: 8), Icon(_showBalance ? Icons.visibility_off_rounded : Icons.visibility_rounded, color: Colors.white, size: 22)])),
                        ],
                      ),
                      ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppColors.primaryBlue, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10)), icon: const Icon(Icons.add_circle_outline_rounded, size: 18), label: Text(widget.state.t('অ্যাড ব্যালেন্স', 'Add balance'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AddBalanceScreen(api: widget.api, state: widget.state, onSuccessRefresh: _refresh)))),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      InkWell(onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TransferScreen(api: widget.api, state: widget.state, onSuccessRefresh: _refresh))), borderRadius: BorderRadius.circular(12), child: Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), decoration: BoxDecoration(color: Colors.white.withAlpha(36), borderRadius: BorderRadius.circular(12)), child: Row(children: [const Icon(Icons.send_rounded, color: Colors.white, size: 17), const SizedBox(width: 6), Text(widget.state.t('ট্রান্সফার', 'Transfer'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13))]))),
                      if (allowMinus)
                        Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: Colors.black.withAlpha(75), borderRadius: BorderRadius.circular(10)), child: Text(minusLimit > 0 ? '${widget.state.t("বাকি লিমিট", "Due Limit")}: ${widget.state.formatBdt(minusLimit)}' : widget.state.t('বাকি সুবিধা চালু', 'Credit Active'), style: const TextStyle(color: Colors.amberAccent, fontSize: 11.5, fontWeight: FontWeight.w700)))
                      else
                        Text('Wallet • BDT', style: TextStyle(color: Colors.white.withAlpha(195), fontSize: 12, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Text(widget.state.t('কুইক লিংক', 'Quick Link'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            Row(children: [
              _quickCard(widget.state.t('রিচার্জ', 'Recharge'), Icons.phone_android_rounded, AppColors.primaryBlue, _openRecharge),
              const SizedBox(width: 10),
              _quickCard(widget.state.t('বিকাশ/নগদ', 'bKash/Nagad'), Icons.account_balance_wallet_rounded, AppColors.bkashPink, _openMbanking),
              const SizedBox(width: 10),
              _quickCard(widget.state.t('অফার', 'Offer'), Icons.local_offer_rounded, Colors.deepOrange, _openOffer),
              const SizedBox(width: 10),
              _quickCard(widget.state.t('মাই শপ', 'My Shop'), Icons.storefront_rounded, AppColors.emerald, _openShop),
            ]),
            const SizedBox(height: 22),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(widget.state.t('সাম্প্রতিক লেনদেন', 'History'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)), TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => HistoryScreen(api: widget.api, state: widget.state))), child: Text(widget.state.t('সব দেখুন', 'See All'), style: const TextStyle(fontWeight: FontWeight.w700)))]),
            if (_loading)
              const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
            else if (widget.state.recentHistory.isEmpty)
              Container(padding: const EdgeInsets.all(24), decoration: BoxDecoration(color: AppColors.cardBg(context), borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.cardBorder(context))), child: Center(child: Text(widget.state.t('এখনো কোনো লেনদেন হয়নি', 'No recent history yet'))))
            else
              ...widget.state.recentHistory.take(8).map((item) => HistoryTileCard(item: Map<String, dynamic>.from(item), state: widget.state)),
          ],
        ),
      ),
    );
  }

  Widget _quickCard(String title, IconData icon, Color color, VoidCallback onTap) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
          decoration: BoxDecoration(color: AppColors.cardBg(context), borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.cardBorder(context, color), width: 1.3), boxShadow: [BoxShadow(color: Colors.black.withAlpha(14), blurRadius: 8, offset: const Offset(0, 3))]),
          child: Column(children: [Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: color.withAlpha(32), shape: BoxShape.circle), child: Icon(icon, color: color, size: 24)), const SizedBox(height: 8), Text(title, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700))]),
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
      {'title': widget.state.t('মোবাইল রিচার্জ', 'Mobile Recharge'), 'sub': 'GP • Robi • BL • Airtel', 'icon': Icons.phone_android_rounded, 'color': AppColors.primaryBlue, 'tap': _openRecharge},
      {'title': widget.state.t('বিকাশ / নগদ', 'bKash / Nagad'), 'sub': 'Send Money • Cash In', 'icon': Icons.account_balance_wallet_rounded, 'color': AppColors.bkashPink, 'tap': _openMbanking},
      {'title': widget.state.t('অফার', 'Offer'), 'sub': 'Minutes • Internet • Bundle', 'icon': Icons.local_offer_rounded, 'color': Colors.deepOrange, 'tap': _openOffer},
      {'title': widget.state.t('মাই শপ', 'My Shop'), 'sub': 'Products & Digital Store', 'icon': Icons.storefront_rounded, 'color': AppColors.emerald, 'tap': _openShop},
      {'title': customActive ? customTitle : widget.state.t('খালি ফোল্ডার (নতুন সার্ভিস)', 'Future Service Slot'), 'sub': customActive ? 'Active Service' : widget.state.t('পরবর্তীতে অ্যাড করা যাবে', 'Reserved empty slot'), 'icon': customActive ? Icons.star_rounded : Icons.add_box_outlined, 'color': Colors.blueGrey, 'tap': () { ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(customActive ? '$customTitle চালু আছে!' : widget.state.t('এই স্লটটি আপনার ভবিষ্যতের নতুন সার্ভিসের জন্য সংরক্ষিত।', 'Reserved slot for future service.')))); }},
    ];

    return Scaffold(
      appBar: AppBar(title: Text(widget.state.t('সকল সার্ভিস', 'All Services')), backgroundColor: AppColors.primaryBlue, foregroundColor: Colors.white),
      body: GridView.builder(
        padding: const EdgeInsets.all(16),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, childAspectRatio: 1.08, crossAxisSpacing: 14, mainAxisSpacing: 14),
        itemCount: folders.length,
        itemBuilder: (_, i) {
          final f = folders[i];
          final col = f['color'] as Color;
          return InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: f['tap'] as VoidCallback,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: AppColors.cardBg(context), borderRadius: BorderRadius.circular(20), border: Border.all(color: AppColors.cardBorder(context, col), width: 1.3), boxShadow: [BoxShadow(color: Colors.black.withAlpha(14), blurRadius: 12, offset: const Offset(0, 4))]),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: col.withAlpha(32), borderRadius: BorderRadius.circular(16)), child: Icon(f['icon'] as IconData, color: col, size: 34)), const SizedBox(height: 12), Text(f['title'] as String, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)), const SizedBox(height: 4), Text(f['sub'] as String, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: Colors.grey.shade500))]),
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
            decoration: const BoxDecoration(gradient: LinearGradient(colors: [AppColors.deepNavy, AppColors.primaryBlue, AppColors.emerald])),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _brandAvatar(58),
                const SizedBox(height: 12),
                Text(phone, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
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
          ListTile(leading: const Icon(Icons.system_update_rounded, color: AppColors.primaryBlue), title: Text('${widget.state.t("অ্যাপ আপডেট চেক করুন", "Check App Update")} (v$kAppVersion)'), onTap: () { Navigator.pop(context); _checkAppUpdate(); }),
          ListTile(leading: const Icon(Icons.language_rounded, color: AppColors.emerald), title: Text(widget.state.isBangla ? 'ভাষা: বাংলা (Switch to EN)' : 'Language: English (বাংলায় দেখুন)'), onTap: () => widget.state.toggleLanguage()),
          ListTile(leading: Icon(widget.state.themeMode == ThemeMode.dark ? Icons.light_mode_rounded : Icons.dark_mode_rounded, color: Colors.indigo), title: Text(widget.state.themeMode == ThemeMode.dark ? 'Light Mode' : 'Dark Mode'), onTap: () => widget.state.toggleTheme()),
          ListTile(leading: const Icon(Icons.logout_rounded, color: Colors.redAccent), title: Text(widget.state.t('লগআউট', 'Logout'), style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w700)), onTap: () async { Navigator.pop(context); await NativeNotifier.stopBackgroundService(); await widget.api.logout(); widget.state.noticeShownThisSession = false; widget.onLogout(); }),
        ],
      ),
    );
  }
}
