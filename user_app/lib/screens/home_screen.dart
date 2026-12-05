import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import '../models/wallet_models.dart';
import '../services/api_service.dart';
import '../services/notification_service.dart';
import '../widgets/balance_card.dart';
import '../widgets/transaction_tile.dart';
import 'request_flow_screen.dart';
import 'history_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  final ApiService api;
  final VoidCallback onToggleTheme;

  const HomeScreen({super.key, required this.api, required this.onToggleTheme});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final NotificationService _realtime = NotificationService();
  int _tabIndex = 0;
  WalletBalance? _balance;
  List<TransactionItem> _history = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
    _initRealtime();
  }

  Future<void> _initRealtime() async {
    final userId = await widget.api.getUserId();
    if (userId != null) {
      _realtime.connectRealtime(
        userId: userId,
        onTxUpdate: (data) {
          _loadData();
          if (!mounted) return;
          final status = data['status'];
          final msg = status == 'SUCCESS'
              ? 'আপনার লেনদেন অনুমোদিত হয়েছে ও ব্যালেন্স আপডেট হয়েছে!'
              : 'আপনার রিকোয়েস্ট বাতিল করা হয়েছে।';
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
        },
      );
    }
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        widget.api.getBalance(),
        widget.api.getHistory(),
      ]);
      if (!mounted) return;
      setState(() {
        _balance = results[0] as WalletBalance;
        _history = results[1] as List<TransactionItem>;
      });
    } catch (_) {
      // Handled silently on initial load; pull-to-refresh available
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _realtime.disconnect();
    super.dispose();
  }

  Future<void> _openRequestFlow() async {
    final updated = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => RequestFlowScreen(
          api: widget.api,
          availableBalanceMajor: _balance?.availableMajor ?? 0.0,
        ),
      ),
    );
    if (updated == true) _loadData();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      RefreshIndicator(
        onRefresh: _loadData,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            BalanceCard(balance: _balance, loading: _loading),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _openRequestFlow,
                    icon: const Icon(Icons.send_rounded),
                    label: Text('send_money'.tr()),
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _openRequestFlow,
                    icon: const Icon(Icons.request_page_rounded),
                    label: Text('request_money'.tr()),
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            Text(
              'recent_transactions'.tr(),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            if (_history.isEmpty && !_loading)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Center(child: Text('no_transactions'.tr())),
              )
            else
              ..._history.take(6).map((tx) => TransactionTile(item: tx)),
          ],
        ),
      ),
      HistoryScreen(transactions: _history, onRefresh: _loadData),
      SettingsScreen(
        api: widget.api,
        onToggleTheme: widget.onToggleTheme,
        onBalanceChanged: _loadData,
      ),
    ];

    return Scaffold(
      appBar: AppBar(title: Text('app_name'.tr())),
      body: pages[_tabIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) => setState(() => _tabIndex = i),
        destinations: [
          NavigationDestination(icon: const Icon(Icons.account_balance_wallet_rounded), label: 'home'.tr()),
          NavigationDestination(icon: const Icon(Icons.history_rounded), label: 'history'.tr()),
          NavigationDestination(icon: const Icon(Icons.settings_rounded), label: 'settings'.tr()),
        ],
      ),
    );
  }
}
