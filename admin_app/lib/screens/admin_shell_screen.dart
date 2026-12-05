import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:intl/intl.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
import '../services/admin_api_service.dart';
import '../services/session_timeout_service.dart';
import '../theme/app_theme.dart';
import '../widgets/stat_card.dart';
import 'admin_login_screen.dart';

class AdminShellScreen extends StatefulWidget {
  final AdminApiService api;
  final VoidCallback onToggleTheme;

  const AdminShellScreen({super.key, required this.api, required this.onToggleTheme});

  @override
  State<AdminShellScreen> createState() => _AdminShellScreenState();
}

class _AdminShellScreenState extends State<AdminShellScreen> {
  final SessionTimeoutService _timeout = SessionTimeoutService();
  io.Socket? _socket;

  int _selectedIndex = 0;
  Map<String, dynamic> _stats = {};
  List<Map<String, dynamic>> _pending = [];
  List<Map<String, dynamic>> _users = [];
  List<Map<String, dynamic>> _logs = [];
  bool _loading = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _timeout.start(_forceLogout);
    _refreshAll();
    _connectSocket();
  }

  void _connectSocket() {
    final socketUrl = AdminApiService.baseUrl.replaceAll('/api/v1', '');
    _socket = io.io(
      socketUrl,
      io.OptionBuilder().setTransports(['websocket']).enableAutoConnect().build(),
    );
    _socket?.on('admin:new_request', (_) => _refreshAll());
  }

  Future<void> _refreshAll() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final results = await Future.wait([
        widget.api.getDashboard(),
        widget.api.getPendingRequests(),
        widget.api.getUsers(),
        widget.api.getAuditLogs(),
      ]);
      if (!mounted) return;
      setState(() {
        _stats = results[0] as Map<String, dynamic>;
        _pending = results[1] as List<Map<String, dynamic>>;
        _users = results[2] as List<Map<String, dynamic>>;
        _logs = results[3] as List<Map<String, dynamic>>;
      });
    } catch (e) {
      if (mounted) setState(() => _loadError = 'সার্ভারের সাথে সংযোগ ব্যর্থ হয়েছে: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _forceLogout() async {
    await widget.api.logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => AdminLoginScreen(api: widget.api, onToggleTheme: widget.onToggleTheme),
      ),
      (_) => false,
    );
  }

  Future<void> _approve(String id) async {
    await widget.api.approveRequest(id);
    await _refreshAll();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('রিকোয়েস্ট অনুমোদিত হয়েছে ও লেজার আপডেট হয়েছে')),
      );
    }
  }

  Future<void> _reject(String id) async {
    final reasonCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('reject'.tr()),
        content: TextField(
          controller: reasonCtrl,
          decoration: InputDecoration(hintText: 'reject_reason_hint'.tr()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text('reject'.tr())),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.api.rejectRequest(id, reasonCtrl.text);
      await _refreshAll();
    }
  }

  @override
  void dispose() {
    _timeout.stop();
    _socket?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width >= 800;
    final body = _buildTabBody();

    return Listener(
      onPointerDown: (_) => _timeout.reset(),
      child: Scaffold(
        appBar: AppBar(
          title: Text('admin_title'.tr()),
          actions: [
            IconButton(onPressed: _refreshAll, icon: const Icon(Icons.refresh_rounded)),
          ],
        ),
        body: isWide
            ? Row(
                children: [
                  NavigationRail(
                    selectedIndex: _selectedIndex,
                    onDestinationSelected: (i) => setState(() => _selectedIndex = i),
                    labelType: NavigationRailLabelType.all,
                    destinations: [
                      NavigationRailDestination(icon: const Icon(Icons.dashboard_rounded), label: Text('dashboard'.tr())),
                      NavigationRailDestination(icon: const Icon(Icons.pending_actions_rounded), label: Text('requests'.tr())),
                      NavigationRailDestination(icon: const Icon(Icons.people_alt_rounded), label: Text('users'.tr())),
                      NavigationRailDestination(icon: const Icon(Icons.fact_check_rounded), label: Text('audit_logs'.tr())),
                      NavigationRailDestination(icon: const Icon(Icons.person_rounded), label: Text('profile'.tr())),
                    ],
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(child: body),
                ],
              )
            : body,
        bottomNavigationBar: isWide
            ? null
            : NavigationBar(
                selectedIndex: _selectedIndex,
                onDestinationSelected: (i) => setState(() => _selectedIndex = i),
                destinations: [
                  NavigationDestination(icon: const Icon(Icons.dashboard_rounded), label: 'dashboard'.tr()),
                  NavigationDestination(icon: const Icon(Icons.pending_actions_rounded), label: 'requests'.tr()),
                  NavigationDestination(icon: const Icon(Icons.people_alt_rounded), label: 'users'.tr()),
                  NavigationDestination(icon: const Icon(Icons.fact_check_rounded), label: 'audit_logs'.tr()),
                  NavigationDestination(icon: const Icon(Icons.person_rounded), label: 'profile'.tr()),
                ],
              ),
      ),
    );
  }

  Widget _buildTabBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded, size: 48, color: Colors.red),
              const SizedBox(height: 12),
              Text(_loadError!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _refreshAll,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('আবার চেষ্টা করুন'),
              ),
            ],
          ),
        ),
      );
    }
    switch (_selectedIndex) {
      case 0:
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                SizedBox(
                  width: 280,
                  child: StatCard(
                    title: 'total_users'.tr(),
                    value: '${_stats['totalUsers'] ?? 0}',
                    icon: Icons.people_rounded,
                    color: AdminTheme.primaryDeep,
                  ),
                ),
                SizedBox(
                  width: 280,
                  child: StatCard(
                    title: 'today_requests'.tr(),
                    value: '${_stats['todayRequests'] ?? 0}',
                    icon: Icons.today_rounded,
                    color: AdminTheme.positiveGreen,
                  ),
                ),
                SizedBox(
                  width: 280,
                  child: StatCard(
                    title: 'pending_requests'.tr(),
                    value: '${_stats['pendingRequests'] ?? 0}',
                    icon: Icons.hourglass_bottom_rounded,
                    color: AdminTheme.pendingAmber,
                  ),
                ),
                SizedBox(
                  width: 300,
                  child: StatCard(
                    title: 'ledger_status'.tr(),
                    value: (_stats['ledgerBalanced'] ?? true) ? 'balanced'.tr() : 'MISMATCH',
                    icon: Icons.verified_rounded,
                    color: (_stats['ledgerBalanced'] ?? true)
                        ? AdminTheme.positiveGreen
                        : AdminTheme.rejectedRed,
                  ),
                ),
              ],
            ),
          ],
        );

      case 1:
        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columns: [
              DataColumn(label: Text('sender'.tr())),
              DataColumn(label: Text('recipient'.tr())),
              DataColumn(label: Text('amount'.tr())),
              DataColumn(label: Text('actions'.tr())),
            ],
            rows: _pending.map((tx) {
              final amt = (int.tryParse('${tx['amount_minor'] ?? 0}') ?? 0) / 100.0;
              return DataRow(cells: [
                DataCell(Text('${tx['sender_name'] ?? 'User'} (${tx['sender_phone'] ?? ''})')),
                DataCell(Text('${tx['recipient_name'] ?? ''} (${tx['recipient_phone'] ?? ''})')),
                DataCell(Text('৳ ${NumberFormat('#,##0.00').format(amt)}')),
                DataCell(Row(
                  children: [
                    FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: AdminTheme.positiveGreen),
                      onPressed: () => _approve(tx['id']),
                      child: Text('approve'.tr()),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: AdminTheme.rejectedRed),
                      onPressed: () => _reject(tx['id']),
                      child: Text('reject'.tr()),
                    ),
                  ],
                )),
              ]);
            }).toList(),
          ),
        );

      case 2:
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: _users.length,
          itemBuilder: (_, idx) {
            final u = _users[idx];
            final bal = (int.tryParse('${u['ledger_balance_minor'] ?? 0}') ?? 0) / 100.0;
            final isActive = u['is_active'] == true;
            final isLocked = u['locked_until'] != null;
            return Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: (isActive ? AdminTheme.positiveGreen : AdminTheme.rejectedRed).withOpacity(0.15),
                  child: Icon(Icons.person, color: isActive ? AdminTheme.positiveGreen : AdminTheme.rejectedRed),
                ),
                title: Text('${u['full_name']} (${u['phone']})'),
                subtitle: Text('${u['email']} • Balance: ৳ ${NumberFormat('#,##0.00').format(bal)}'),
                trailing: Wrap(
                  spacing: 8,
                  children: [
                    if (isLocked)
                      OutlinedButton(
                        onPressed: () async {
                          await widget.api.unlockUser(u['id']);
                          _refreshAll();
                        },
                        child: Text('unlock'.tr()),
                      ),
                    FilledButton.tonal(
                      onPressed: () async {
                        await widget.api.toggleUserStatus(u['id']);
                        _refreshAll();
                      },
                      child: Text(isActive ? 'suspend'.tr() : 'activate'.tr()),
                    ),
                  ],
                ),
              ),
            );
          },
        );

      case 3:
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: _logs.length,
          itemBuilder: (_, idx) {
            final log = _logs[idx];
            return Card(
              child: ListTile(
                leading: const Icon(Icons.shield_rounded),
                title: Text('${log['action']} — ${log['entity_type']}'),
                subtitle: Text(
                  'Actor: ${log['actor_name'] ?? log['actor_role']} | IP: ${log['ip_address'] ?? '-'} | ${log['created_at']}',
                ),
              ),
            );
          },
        );

      default:
        final isBn = context.locale.languageCode == 'bn';
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: SwitchListTile(
                title: Text('language'.tr()),
                value: isBn,
                onChanged: (v) => context.setLocale(v ? const Locale('bn') : const Locale('en')),
              ),
            ),
            Card(
              child: SwitchListTile(
                title: Text('dark_mode'.tr()),
                value: isDark,
                onChanged: (_) => widget.onToggleTheme(),
              ),
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.timer_rounded),
                title: Text('session_timeout_note'.tr()),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: const Icon(Icons.logout_rounded, color: Colors.red),
                title: Text('logout'.tr(), style: const TextStyle(color: Colors.red)),
                onTap: _forceLogout,
              ),
            ),
          ],
        );
    }
  }
}
