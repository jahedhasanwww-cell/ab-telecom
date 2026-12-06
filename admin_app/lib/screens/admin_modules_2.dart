import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/admin_api.dart';
import '../core/admin_state.dart';

class BalanceGatewayScreen extends StatefulWidget {
  final AdminApi api;
  final AdminState state;
  const BalanceGatewayScreen({super.key, required this.api, required this.state});

  @override
  State<BalanceGatewayScreen> createState() => _BalanceGatewayScreenState();
}

class _BalanceGatewayScreenState extends State<BalanceGatewayScreen> {
  List<dynamic> _reqs = [];
  List<dynamic> _sends = [];
  Map<String, dynamic> _gateways = {};
  DateTimeRange? _dateRange;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _fmtDate(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _pickDates() async {
    final r = await showDateRangePicker(context: context, firstDate: DateTime(2024), lastDate: DateTime.now().add(const Duration(days: 1)), initialDateRange: _dateRange);
    if (r != null) { setState(() => _dateRange = r); _load(); }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final from = _dateRange != null ? _fmtDate(_dateRange!.start) : null;
      final to = _dateRange != null ? _fmtDate(_dateRange!.end) : null;
      final res = await Future.wait([
        widget.api.getAddBalanceRequests(from: from, to: to),
        widget.api.getAdminBalanceSends(from: from, to: to),
        widget.api.getSettings(),
      ]);
      _reqs = res[0] as List<dynamic>;
      _sends = res[1] as List<dynamic>;
      final st = res[2] as Map<String, dynamic>;
      _gateways = Map<String, dynamic>.from(st['gateways'] is Map ? st['gateways'] : {});
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  void _approveDialog(Map<String, dynamic> r) {
    final pinCtrl = TextEditingController();
    final noteCtrl = TextEditingController(text: 'Verified');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Approve ${widget.state.bdt(r['amount_minor'])}?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('User: ${r['user_name']} (${r['user_phone']})\n${r['gateway']} TrxID: ${r['trx_id']}'),
            const SizedBox(height: 12),
            TextField(controller: noteCtrl, decoration: const InputDecoration(labelText: 'Admin Note', border: OutlineInputBorder())),
            const SizedBox(height: 10),
            TextField(controller: pinCtrl, obscureText: true, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'অ্যাডমিন PIN দিন (নিরাপত্তা যাচাই)', border: OutlineInputBorder())),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AdminColors.emerald, foregroundColor: Colors.white),
            onPressed: () async {
              try {
                await widget.api.approveAddBalance(r['id'].toString(), noteCtrl.text.trim(), pinCtrl.text.trim());
                if (ctx.mounted) Navigator.pop(ctx);
                _load();
              } catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.api.extractError(e)), backgroundColor: Colors.red));
              }
            },
            child: const Text('Approve & Credit'),
          ),
        ],
      ),
    );
  }

  void _adminSendDialog() {
    final phoneCtrl = TextEditingController();
    final amtCtrl = TextEditingController();
    final noteCtrl = TextEditingController(text: 'Admin Deposit');
    final pinCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('সরাসরি ব্যালেন্স পাঠান (Admin Send)'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: phoneCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'User Mobile Number', border: OutlineInputBorder())),
              const SizedBox(height: 8),
              TextField(controller: amtCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Amount (৳)', border: OutlineInputBorder())),
              const SizedBox(height: 8),
              TextField(controller: noteCtrl, decoration: const InputDecoration(labelText: 'Note', border: OutlineInputBorder())),
              const SizedBox(height: 8),
              TextField(controller: pinCtrl, obscureText: true, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'অ্যাডমিন PIN দিন', border: OutlineInputBorder())),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              try {
                final msg = await widget.api.adminSendBalance(phoneCtrl.text.trim(), ((double.tryParse(amtCtrl.text) ?? 0) * 100).round(), noteCtrl.text.trim(), pinCtrl.text.trim());
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: AdminColors.emerald));
                _load();
              } catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.api.extractError(e)), backgroundColor: Colors.red));
              }
            },
            child: const Text('Send Balance'),
          ),
        ],
      ),
    );
  }

  void _editGatewayDialog() {
    final bkCtrl = TextEditingController(text: _gateways['bKash']?.toString() ?? '');
    final ngCtrl = TextEditingController(text: _gateways['Nagad']?.toString() ?? '');
    final ntCtrl = TextEditingController(text: _gateways['note']?.toString() ?? '');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Payment Gateway Numbers'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: bkCtrl, decoration: const InputDecoration(labelText: 'bKash Number', border: OutlineInputBorder())),
            const SizedBox(height: 8),
            TextField(controller: ngCtrl, decoration: const InputDecoration(labelText: 'Nagad Number', border: OutlineInputBorder())),
            const SizedBox(height: 8),
            TextField(controller: ntCtrl, decoration: const InputDecoration(labelText: 'Instruction Note', border: OutlineInputBorder())),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              await widget.api.updateSetting('gateways', {'bKash': bkCtrl.text.trim(), 'Nagad': ngCtrl.text.trim(), 'note': ntCtrl.text.trim()});
              if (ctx.mounted) Navigator.pop(ctx);
              _load();
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.state.t('ব্যালেন্স ও গেটওয়ে', 'Balance & Gateway')),
          backgroundColor: AdminColors.navy,
          foregroundColor: Colors.white,
          actions: [
            IconButton(tooltip: 'Date Filter', icon: Icon(Icons.date_range_rounded, color: _dateRange != null ? AdminColors.gold : null), onPressed: _pickDates),
            IconButton(tooltip: 'Gateway Numbers', icon: const Icon(Icons.account_balance_rounded), onPressed: _editGatewayDialog),
            IconButton(tooltip: 'Admin Send Balance', icon: const Icon(Icons.send_rounded, color: AdminColors.gold), onPressed: _adminSendDialog),
          ],
          bottom: TabBar(
            labelColor: AdminColors.gold,
            unselectedLabelColor: Colors.white70,
            tabs: [
              Tab(text: widget.state.t('অ্যাড রিকোয়েস্ট', 'Add Requests')),
              Tab(text: widget.state.t('অ্যাডমিন সেন্ড লগ', 'Admin Sent Log')),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(backgroundColor: AdminColors.gold, foregroundColor: AdminColors.navy, icon: const Icon(Icons.send_rounded), label: const Text('Send Balance', style: TextStyle(fontWeight: FontWeight.w800)), onPressed: _adminSendDialog),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  if (_dateRange != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                      color: AdminColors.indigo.withAlpha(35),
                      child: Row(children: [
                        Expanded(child: Text('${_fmtDate(_dateRange!.start)} → ${_fmtDate(_dateRange!.end)}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                        TextButton(onPressed: () { setState(() => _dateRange = null); _load(); }, child: const Text('Clear')),
                      ]),
                    ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        // Tab 1: Add Balance Requests
                        _reqs.isEmpty
                            ? const Center(child: Text('কোনো ব্যালেন্স অ্যাড রিকোয়েস্ট নেই'))
                            : RefreshIndicator(
                                onRefresh: _load,
                                child: ListView.builder(
                                  padding: const EdgeInsets.all(14),
                                  itemCount: _reqs.length,
                                  itemBuilder: (_, i) {
                                    final r = Map<String, dynamic>.from(_reqs[i]);
                                    final pending = r['status'] == 'PENDING';
                                    return Card(
                                      margin: const EdgeInsets.only(bottom: 10),
                                      child: Padding(
                                        padding: const EdgeInsets.all(14),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text('${r['gateway']} • TrxID: ${r['trx_id']}', style: const TextStyle(fontWeight: FontWeight.w800)), Text(widget.state.bdt(r['amount_minor']), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: AdminColors.emerald))]),
                                            const SizedBox(height: 4),
                                            Text('User: ${r['user_name']} (${r['user_phone']}) • Sender: ${r['sender_number']}'),
                                            Text('Status: ${r['status']} • ${(r['created_at']?.toString() ?? '').replaceFirst('T', ' ').split('.').first}', style: TextStyle(color: pending ? Colors.orange : AdminColors.emerald, fontWeight: FontWeight.w700, fontSize: 12)),
                                            if (pending) ...[
                                              const SizedBox(height: 10),
                                              Row(
                                                children: [
                                                  Expanded(child: ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: AdminColors.emerald, foregroundColor: Colors.white), onPressed: () => _approveDialog(r), child: const Text('Approve (PIN)'))),
                                                  const SizedBox(width: 10),
                                                  Expanded(child: OutlinedButton(style: OutlinedButton.styleFrom(foregroundColor: Colors.redAccent), onPressed: () async { await widget.api.cancelAddBalance(r['id'].toString(), 'Invalid TrxID'); _load(); }, child: const Text('Reject'))),
                                                ],
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                        // Tab 2: Who Received Direct Balance from Admin!
                        _sends.isEmpty
                            ? const Center(child: Text('এখনো সরাসরি কাউকে ব্যালেন্স পাঠানো হয়নি'))
                            : RefreshIndicator(
                                onRefresh: _load,
                                child: ListView.builder(
                                  padding: const EdgeInsets.all(14),
                                  itemCount: _sends.length,
                                  itemBuilder: (_, i) {
                                    final s = Map<String, dynamic>.from(_sends[i]);
                                    return Card(
                                      margin: const EdgeInsets.only(bottom: 10),
                                      child: ListTile(
                                        leading: const CircleAvatar(backgroundColor: AdminColors.emerald, child: Icon(Icons.arrow_upward_rounded, color: Colors.white)),
                                        title: Text('${s['user_name']} (${s['user_phone']})', style: const TextStyle(fontWeight: FontWeight.w800)),
                                        subtitle: Text('${s['trnx_note'] ?? ''}\n${(s['created_at']?.toString() ?? '').replaceFirst('T', ' ').split('.').first}'),
                                        trailing: Text(widget.state.bdt(s['amount_minor']), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: AdminColors.gold)),
                                      ),
                                    );
                                  },
                                ),
                              ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

// 6. Membership Levels (FIXED! + Separate Commissions for Recharge, bKash/Nagad, Offer & My Shop!)
class MembershipAdminScreen extends StatefulWidget {
  final AdminApi api;
  final AdminState state;
  const MembershipAdminScreen({super.key, required this.api, required this.state});

  @override
  State<MembershipAdminScreen> createState() => _MembershipAdminScreenState();
}

class _MembershipAdminScreenState extends State<MembershipAdminScreen> {
  List<dynamic> _plans = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      _plans = await widget.api.getMemberships();
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  void _editPlan(Map<String, dynamic> p) {
    final priceCtrl = TextEditingController(text: (toDoubleSafe(p['price_minor']) / 100).toStringAsFixed(0));
    final rechCtrl = TextEditingController(text: toDoubleSafe(p['recharge_commission_pct']).toString());
    final mbankCtrl = TextEditingController(text: toDoubleSafe(p['mbanking_commission_pct']).toString());
    final offerPctCtrl = TextEditingController(text: toDoubleSafe(p['offer_commission_pct']).toString());
    final shopPctCtrl = TextEditingController(text: toDoubleSafe(p['shop_commission_pct']).toString());
    final offerExtraCtrl = TextEditingController(text: (toDoubleSafe(p['offer_extra_discount_minor']) / 100).toStringAsFixed(0));

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Edit ${p['title']} Membership'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: priceCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Upgrade Fee (৳)', border: OutlineInputBorder())),
              const SizedBox(height: 8),
              TextField(controller: rechCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Mobile Recharge Commission (%)', border: OutlineInputBorder())),
              const SizedBox(height: 8),
              TextField(controller: mbankCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'bKash / Nagad Commission (%)', border: OutlineInputBorder())),
              const SizedBox(height: 8),
              TextField(controller: offerPctCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Offer Commission (%)', border: OutlineInputBorder())),
              const SizedBox(height: 8),
              TextField(controller: offerExtraCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Offer Extra Flat Discount (৳)', border: OutlineInputBorder())),
              const SizedBox(height: 8),
              TextField(controller: shopPctCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'My Shop Commission (%)', border: OutlineInputBorder())),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              try {
                await widget.api.updateMembership(p['code'].toString(), {
                  'priceMinor': ((double.tryParse(priceCtrl.text.trim()) ?? 0) * 100).round(),
                  'rechargeCommissionPct': double.tryParse(rechCtrl.text.trim()) ?? 0,
                  'mbankingCommissionPct': double.tryParse(mbankCtrl.text.trim()) ?? 0,
                  'offerCommissionPct': double.tryParse(offerPctCtrl.text.trim()) ?? 0,
                  'shopCommissionPct': double.tryParse(shopPctCtrl.text.trim()) ?? 0,
                  'offerExtraDiscountMinor': ((double.tryParse(offerExtraCtrl.text.trim()) ?? 0) * 100).round(),
                });
                if (ctx.mounted) Navigator.pop(ctx);
                _load();
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Membership updated!'), backgroundColor: AdminColors.emerald));
              } catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.api.extractError(e)), backgroundColor: Colors.red));
              }
            },
            child: const Text('Save Changes'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.state.t('মেম্বারশিপ লেভেল (Premium / Pro)', 'Membership Levels')), backgroundColor: AdminColors.navy, foregroundColor: Colors.white),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              padding: const EdgeInsets.all(14),
              itemCount: _plans.length,
              itemBuilder: (_, i) {
                final p = Map<String, dynamic>.from(_plans[i]);
                final isPro = p['code'] == 'PRO';
                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(backgroundColor: AdminColors.indigo, child: Icon(isPro ? Icons.diamond_rounded : Icons.workspace_premium_rounded, color: AdminColors.gold)),
                            const SizedBox(width: 12),
                            Expanded(child: Text('${p['title']} (Fee: ${widget.state.bdt(p['price_minor'])})', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
                            ElevatedButton(onPressed: () => _editPlan(p), child: const Text('Edit')),
                          ],
                        ),
                        const Divider(height: 18),
                        Text('• Recharge: ${toDoubleSafe(p['recharge_commission_pct'])}%  |  bKash/Nagad: ${toDoubleSafe(p['mbanking_commission_pct'])}%'),
                        Text('• Offer: ${toDoubleSafe(p['offer_commission_pct'])}% (+${widget.state.bdt(p['offer_extra_discount_minor'])})  |  My Shop: ${toDoubleSafe(p['shop_commission_pct'])}%'),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class NoticeHelplineScreen extends StatefulWidget {
  final AdminApi api;
  final AdminState state;
  const NoticeHelplineScreen({super.key, required this.api, required this.state});

  @override
  State<NoticeHelplineScreen> createState() => _NoticeHelplineScreenState();
}

class _NoticeHelplineScreenState extends State<NoticeHelplineScreen> {
  List<dynamic> _notices = [];
  final _waCtrl = TextEditingController();
  final _tgCtrl = TextEditingController();
  final _fbCtrl = TextEditingController();
  final _phCtrl = TextEditingController();
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await Future.wait([widget.api.getNotices(), widget.api.getSettings()]);
      _notices = res[0] as List<dynamic>;
      final h = (res[1] as Map<String, dynamic>)['helpline'] ?? {};
      _waCtrl.text = h['whatsapp']?.toString() ?? '';
      _tgCtrl.text = h['telegram']?.toString() ?? '';
      _fbCtrl.text = h['facebook']?.toString() ?? '';
      _phCtrl.text = h['phone']?.toString() ?? '';
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  void _addNoticeDialog() {
    final tCtrl = TextEditingController(text: 'জরুরি নোটিশ | AB Telecom');
    final bCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('নতুন পপআপ নোটিশ যোগ করুন'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: tCtrl, decoration: const InputDecoration(labelText: 'Title', border: OutlineInputBorder())),
            const SizedBox(height: 10),
            TextField(controller: bCtrl, maxLines: 5, decoration: const InputDecoration(labelText: 'Notice Message (বাংলা / Emoji)', border: OutlineInputBorder())),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(onPressed: () async { await widget.api.createNotice(tCtrl.text.trim(), bCtrl.text.trim()); if (ctx.mounted) Navigator.pop(ctx); _load(); }, child: const Text('Publish')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.state.t('নোটিশ ও হেল্পলাইন', 'Notice & Helpline')), backgroundColor: AdminColors.navy, foregroundColor: Colors.white),
      floatingActionButton: FloatingActionButton.extended(backgroundColor: AdminColors.gold, foregroundColor: AdminColors.navy, icon: const Icon(Icons.campaign), label: const Text('Add Notice', style: TextStyle(fontWeight: FontWeight.w800)), onPressed: _addNoticeDialog),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(14),
              children: [
                const Text('Helpline Links (Login & Home)', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 10),
                TextField(controller: _waCtrl, decoration: const InputDecoration(labelText: 'WhatsApp URL', border: OutlineInputBorder())),
                const SizedBox(height: 8),
                TextField(controller: _tgCtrl, decoration: const InputDecoration(labelText: 'Telegram URL', border: OutlineInputBorder())),
                const SizedBox(height: 8),
                TextField(controller: _fbCtrl, decoration: const InputDecoration(labelText: 'Facebook URL', border: OutlineInputBorder())),
                const SizedBox(height: 8),
                TextField(controller: _phCtrl, decoration: const InputDecoration(labelText: 'Helpline Phone', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: AdminColors.emerald, foregroundColor: Colors.white),
                  onPressed: () async {
                    await widget.api.updateSetting('helpline', {'whatsapp': _waCtrl.text.trim(), 'telegram': _tgCtrl.text.trim(), 'facebook': _fbCtrl.text.trim(), 'phone': _phCtrl.text.trim()});
                    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Helpline saved!')));
                  },
                  child: const Text('Save Helpline Links'),
                ),
                const Divider(height: 30),
                const Text('Active Popup Notices', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 10),
                ..._notices.map((n) => Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        title: Text(n['title']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(n['body']?.toString() ?? '', maxLines: 3, overflow: TextOverflow.ellipsis),
                        trailing: IconButton(icon: const Icon(Icons.delete_outline, color: Colors.redAccent), onPressed: () async { await widget.api.deleteNotice(n['id'].toString()); _load(); }),
                      ),
                    )),
              ],
            ),
    );
  }
}

class DeviceAuditScreen extends StatefulWidget {
  final AdminApi api;
  final AdminState state;
  const DeviceAuditScreen({super.key, required this.api, required this.state});

  @override
  State<DeviceAuditScreen> createState() => _DeviceAuditScreenState();
}

class _DeviceAuditScreenState extends State<DeviceAuditScreen> {
  List<dynamic> _devices = [];
  List<dynamic> _logs = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await Future.wait([widget.api.getDevices(), widget.api.getAuditLogs()]);
      _devices = res[0];
      _logs = res[1];
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.state.t('ডিভাইস ও অডিট লগ', 'Devices & Audit')),
          backgroundColor: AdminColors.navy,
          foregroundColor: Colors.white,
          bottom: const TabBar(labelColor: AdminColors.gold, unselectedLabelColor: Colors.white70, tabs: [Tab(text: 'User Devices'), Tab(text: 'Audit Logs')]),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  ListView.builder(
                    padding: const EdgeInsets.all(14),
                    itemCount: _devices.length,
                    itemBuilder: (_, i) {
                      final d = _devices[i];
                      return Card(
                        child: ListTile(
                          leading: const Icon(Icons.smartphone_rounded, color: AdminColors.gold),
                          title: Text('${d['full_name']} (${d['phone']})'),
                          subtitle: Text('${d['device_name']} • IP: ${d['last_ip']}'),
                          trailing: TextButton(onPressed: () async { await widget.api.updateUser(d['user_id'].toString(), {'resetDeviceLock': true, 'unlock': true}); if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Device Lock reset & Account unlocked!'))); }, child: const Text('Reset Lock')),
                        ),
                      );
                    },
                  ),
                  ListView.builder(
                    padding: const EdgeInsets.all(14),
                    itemCount: _logs.length,
                    itemBuilder: (_, i) {
                      final l = _logs[i];
                      return Card(
                        child: ListTile(
                          leading: const Icon(Icons.security_rounded, color: AdminColors.emerald),
                          title: Text(l['action']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                          subtitle: Text('${l['target_type']}: ${l['target_id']}\n${l['created_at']?.toString().split('.').first ?? ''}'),
                        ),
                      );
                    },
                  ),
                ],
              ),
      ),
    );
  }
}

// Users Manager Tab: Tap ANY User -> Opens Full User History Screen! Also Edit User Phone/Password/PIN!
class UsersManagerTab extends StatefulWidget {
  final AdminApi api;
  final AdminState state;
  const UsersManagerTab({super.key, required this.api, required this.state});

  @override
  State<UsersManagerTab> createState() => _UsersManagerTabState();
}

class _UsersManagerTabState extends State<UsersManagerTab> {
  List<dynamic> _users = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      _users = await widget.api.getUsers();
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  void _editUserDialog(Map<String, dynamic> u) {
    final nameCtrl = TextEditingController(text: u['full_name']?.toString() ?? '');
    final phoneCtrl = TextEditingController(text: u['phone']?.toString() ?? '');
    final passCtrl = TextEditingController();
    final pinCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('ইউজার এডিট: ${u['full_name']}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Full Name', border: OutlineInputBorder())),
              const SizedBox(height: 8),
              TextField(controller: phoneCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Mobile Number', border: OutlineInputBorder())),
              const SizedBox(height: 8),
              TextField(controller: passCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'নতুন পাসওয়ার্ড (বদলাতে চাইলে)', border: OutlineInputBorder())),
              const SizedBox(height: 8),
              TextField(controller: pinCtrl, obscureText: true, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'নতুন PIN (বদলাতে চাইলে)', border: OutlineInputBorder())),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              try {
                await widget.api.updateUser(u['id'].toString(), {
                  'fullName': nameCtrl.text.trim(),
                  'phone': phoneCtrl.text.trim(),
                  if (passCtrl.text.isNotEmpty) 'newPassword': passCtrl.text,
                  if (pinCtrl.text.trim().isNotEmpty) 'newPin': pinCtrl.text.trim(),
                });
                if (ctx.mounted) Navigator.pop(ctx);
                _load();
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('User updated!'), backgroundColor: AdminColors.emerald));
              } catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.api.extractError(e)), backgroundColor: Colors.red));
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _addUserDialog() {
    final name = TextEditingController();
    final phone = TextEditingController();
    final pass = TextEditingController(text: 'User@123456');
    final pin = TextEditingController(text: '1234');
    String level = 'PREMIUM';
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('নতুন ইউজার তৈরি করুন (Add User)'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: name, decoration: const InputDecoration(labelText: 'Full Name', border: OutlineInputBorder())),
                const SizedBox(height: 8),
                TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Mobile Number', border: OutlineInputBorder())),
                const SizedBox(height: 8),
                TextField(controller: pass, decoration: const InputDecoration(labelText: 'Password', border: OutlineInputBorder())),
                const SizedBox(height: 8),
                TextField(controller: pin, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'PIN', border: OutlineInputBorder())),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: level,
                  decoration: const InputDecoration(labelText: 'Membership', border: OutlineInputBorder()),
                  items: ['PREMIUM', 'PRO'].map((l) => DropdownMenuItem(value: l, child: Text(l))).toList(),
                  onChanged: (v) => setS(() => level = v ?? 'PREMIUM'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                try {
                  await widget.api.createUser({'fullName': name.text.trim(), 'phone': phone.text.trim(), 'password': pass.text, 'pin': pin.text.trim(), 'membershipLevel': level});
                  if (ctx.mounted) Navigator.pop(ctx);
                  _load();
                } catch (e) {
                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.api.extractError(e)), backgroundColor: Colors.red));
                }
              },
              child: const Text('Create User'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(backgroundColor: AdminColors.gold, foregroundColor: AdminColors.navy, icon: const Icon(Icons.person_add_rounded), label: const Text('Add User', style: TextStyle(fontWeight: FontWeight.w800)), onPressed: _addUserDialog),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.builder(
                padding: const EdgeInsets.all(14),
                itemCount: _users.length,
                itemBuilder: (_, i) {
                  final u = Map<String, dynamic>.from(_users[i]);
                  final isPro = u['membership_level'] == 'PRO';
                  final locked = u['locked_until'] != null;
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => UserDetailHistoryScreen(api: widget.api, state: widget.state, userId: u['id'].toString(), userName: u['full_name']?.toString() ?? 'User'))),
                      leading: CircleAvatar(backgroundColor: AdminColors.indigo, child: Icon(isPro ? Icons.diamond_rounded : Icons.workspace_premium_rounded, color: AdminColors.gold, size: 20)),
                      title: Text('${u['full_name']} (${u['phone'] ?? u['email']})', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                      subtitle: Text('Balance: ${widget.state.bdt(u['balance_minor'])} • Coin: ${toIntSafe(u['coin_balance'])} • ${u['membership_level']}${locked ? " • LOCKED" : ""}\nহিস্টরি দেখতে ট্যাপ করুন'),
                      trailing: PopupMenuButton<String>(
                        onSelected: (act) async {
                          if (act == 'EDIT') { _editUserDialog(u); return; }
                          if (act == 'PRO' || act == 'PREMIUM') await widget.api.updateUser(u['id'].toString(), {'membershipLevel': act});
                          if (act == 'UNLOCK') await widget.api.updateUser(u['id'].toString(), {'unlock': true, 'resetDeviceLock': true, 'isActive': true});
                          if (act == 'SUSPEND') await widget.api.updateUser(u['id'].toString(), {'isActive': u['is_active'] != true});
                          _load();
                        },
                        itemBuilder: (_) => [
                          const PopupMenuItem(value: 'EDIT', child: Text('Edit Phone / Password / PIN')),
                          const PopupMenuItem(value: 'PRO', child: Text('Set Pro Membership')),
                          const PopupMenuItem(value: 'PREMIUM', child: Text('Set Premium Membership')),
                          const PopupMenuItem(value: 'UNLOCK', child: Text('Unlock / Reset Device Lock')),
                          PopupMenuItem(value: 'SUSPEND', child: Text(u['is_active'] == true ? 'Suspend User' : 'Activate User')),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}

class UserDetailHistoryScreen extends StatefulWidget {
  final AdminApi api;
  final AdminState state;
  final String userId;
  final String userName;
  const UserDetailHistoryScreen({super.key, required this.api, required this.state, required this.userId, required this.userName});

  @override
  State<UserDetailHistoryScreen> createState() => _UserDetailHistoryScreenState();
}

class _UserDetailHistoryScreenState extends State<UserDetailHistoryScreen> {
  Map<String, dynamic> _data = {};
  DateTimeRange? _dateRange;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _fmtDate(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _pickDates() async {
    final r = await showDateRangePicker(context: context, firstDate: DateTime(2024), lastDate: DateTime.now().add(const Duration(days: 1)), initialDateRange: _dateRange);
    if (r != null) { setState(() => _dateRange = r); _load(); }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      _data = await widget.api.getUserHistory(
        widget.userId,
        from: _dateRange != null ? _fmtDate(_dateRange!.start) : null,
        to: _dateRange != null ? _fmtDate(_dateRange!.end) : null,
      );
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final u = _data['user'] is Map ? Map<String, dynamic>.from(_data['user']) : {};
    final history = _data['history'] is List ? List<dynamic>.from(_data['history']) : [];
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.userName} — History'),
        backgroundColor: AdminColors.navy,
        foregroundColor: Colors.white,
        actions: [
          IconButton(tooltip: 'Date Filter', icon: Icon(Icons.date_range_rounded, color: _dateRange != null ? AdminColors.gold : null), onPressed: _pickDates),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                if (_dateRange != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    color: AdminColors.indigo.withAlpha(35),
                    child: Row(children: [
                      Expanded(child: Text('${_fmtDate(_dateRange!.start)} → ${_fmtDate(_dateRange!.end)}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                      TextButton(onPressed: () { setState(() => _dateRange = null); _load(); }, child: const Text('Clear')),
                    ]),
                  ),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      _miniBox('বর্তমান ব্যালেন্স', widget.state.bdt(u['balance_minor'] ?? 0), AdminColors.indigo),
                      const SizedBox(width: 8),
                      _miniBox('মোট ব্যালেন্স অ্যাড', widget.state.bdt(_data['totalAddedMinor'] ?? 0), AdminColors.emerald),
                      const SizedBox(width: 8),
                      _miniBox('মোট খরচ', widget.state.bdt(_data['totalSpentMinor'] ?? 0), Colors.deepOrange),
                    ],
                  ),
                ),
                Expanded(
                  child: history.isEmpty
                      ? const Center(child: Text('এই ইউজারের কোনো হিস্টরি নেই'))
                      : RefreshIndicator(
                          onRefresh: _load,
                          child: ListView.builder(
                            padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
                            itemCount: history.length,
                            itemBuilder: (_, i) {
                              final h = Map<String, dynamic>.from(history[i]);
                              final tp = h['order_type']?.toString() ?? '';
                              final isAdd = tp == 'ADD_BALANCE' || tp == 'ADMIN_RECEIVE' || tp == 'TRANSFER_IN';
                              final dt = (h['created_at']?.toString() ?? '').replaceFirst('T', ' ').split('.').first;
                              return Card(
                                margin: const EdgeInsets.only(bottom: 8),
                                child: ListTile(
                                  leading: CircleAvatar(backgroundColor: (isAdd ? AdminColors.emerald : AdminColors.indigo).withAlpha(36), child: Icon(isAdd ? Icons.add_card_rounded : Icons.receipt_long_rounded, color: isAdd ? AdminColors.emerald : AdminColors.gold)),
                                  title: Text('${h['provider']} • $tp (${h['status']})', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                                  subtitle: Text('${h['target_phone']} | ${h['trnx_note'] ?? ''}\n$dt', style: const TextStyle(fontSize: 12)),
                                  trailing: Text('${isAdd ? '+' : '-'}${widget.state.bdt(h['amount_minor'])}', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5, color: isAdd ? AdminColors.emerald : Colors.orangeAccent)),
                                ),
                              );
                            },
                          ),
                        ),
                ),
              ],
            ),
    );
  }

  Widget _miniBox(String label, String val, Color c) => Expanded(
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: c.withAlpha(36), borderRadius: BorderRadius.circular(12), border: Border.all(color: c)),
          child: Column(children: [Text(label, style: const TextStyle(fontSize: 10.5), textAlign: TextAlign.center), const SizedBox(height: 4), FittedBox(child: Text(val, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14)))]),
        ),
      );
}

// Settings Tab: Auto-Lock PIN Timer + Coin Exchange Rate + Zero-Miss Telegram + Device Lock + Credentials
class AdminSettingsTab extends StatefulWidget {
  final AdminApi api;
  final AdminState state;
  final VoidCallback onLogout;
  final VoidCallback onManualLock;
  const AdminSettingsTab({super.key, required this.api, required this.state, required this.onLogout, required this.onManualLock});

  @override
  State<AdminSettingsTab> createState() => _AdminSettingsTabState();
}

class _AdminSettingsTabState extends State<AdminSettingsTab> {
  final _botTokenCtrl = TextEditingController();
  final _chatIdCtrl = TextEditingController();
  final _coinRateCtrl = TextEditingController(text: '1.0');
  final _minCoinsCtrl = TextEditingController(text: '50');
  bool _tgEnabled = false;
  bool _adminDeviceLock = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await Future.wait([widget.api.getSettings(), widget.api.getMe()]);
      final st = res[0];
      final notif = st['notifications'] ?? {};
      _tgEnabled = notif['telegramEnabled'] == true;
      _botTokenCtrl.text = notif['telegramBotToken']?.toString() ?? '';
      _chatIdCtrl.text = notif['telegramChatId']?.toString() ?? '';
      final coin = st['coin_settings'] ?? {};
      _coinRateCtrl.text = '${toDoubleSafe(coin['coinRateBdt'], 1.0)}';
      _minCoinsCtrl.text = '${toIntSafe(coin['minWithdrawCoins'], 50)}';
      _adminDeviceLock = (res[1])['deviceLock'] == true;
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  void _updateCredentialsDialog() {
    final curPin = TextEditingController();
    final newPhone = TextEditingController();
    final newPass = TextEditingController();
    final newPin = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('অ্যাডমিন লগইন তথ্য পরিবর্তন'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: curPin, obscureText: true, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'বর্তমান অ্যাডমিন PIN *', border: OutlineInputBorder())),
              const SizedBox(height: 8),
              TextField(controller: newPhone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'নতুন মোবাইল নম্বর (ঐচ্ছিক)', border: OutlineInputBorder())),
              const SizedBox(height: 8),
              TextField(controller: newPass, obscureText: true, decoration: const InputDecoration(labelText: 'নতুন পাসওয়ার্ড (ঐচ্ছিক)', border: OutlineInputBorder())),
              const SizedBox(height: 8),
              TextField(controller: newPin, obscureText: true, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'নতুন PIN ৪-৬ ডিজিট (ঐচ্ছিক)', border: OutlineInputBorder())),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              try {
                final msg = await widget.api.updateOwnCredentials(currentPin: curPin.text.trim(), newPhone: newPhone.text, newPassword: newPass.text, newPin: newPin.text);
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: AdminColors.emerald));
              } catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.api.extractError(e)), backgroundColor: Colors.red));
              }
            },
            child: const Text('Update'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // 1. Coin Exchange Rate Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [const Icon(Icons.monetization_on_rounded, color: AdminColors.gold), const SizedBox(width: 8), Text(widget.state.t('কয়েন এক্সচেঞ্জ রেট সেটিংস', 'Coin Exchange Rate'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))]),
                const SizedBox(height: 10),
                TextField(controller: _coinRateCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: '1 Coin = কত টাকা (৳)? (যেমন: 1.0 বা 0.5)', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(controller: _minCoinsCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'সর্বনিম্ন উইথড্র কয়েন (যেমন: 50)', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: AdminColors.gold, foregroundColor: AdminColors.navy),
                    onPressed: () async {
                      await widget.api.updateSetting('coin_settings', {
                        'coinRateBdt': double.tryParse(_coinRateCtrl.text.trim()) ?? 1.0,
                        'minWithdrawCoins': int.tryParse(_minCoinsCtrl.text.trim()) ?? 50,
                      });
                      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Coin Exchange Rate saved!'), backgroundColor: AdminColors.emerald));
                    },
                    child: const Text('Save Coin Rate', style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        // 2. PIN Auto-Lock Timer Card (Fixes instant lock!)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [const Icon(Icons.timer_rounded, color: AdminColors.gold), const SizedBox(width: 8), Text(widget.state.t('অ্যাডমিন PIN অটো-লক টাইমার', 'Admin PIN Auto-Lock Timer'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))]),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    {'m': 0, 'l': 'অফ (Off)'},
                    {'m': 5, 'l': '৫ মিনিট'},
                    {'m': 15, 'l': '১৫ মিনিট'},
                    {'m': 30, 'l': '৩০ মিনিট'},
                  ].map((opt) {
                    final m = opt['m'] as int;
                    return ChoiceChip(
                      selected: widget.state.autoLockMinutes == m,
                      label: Text(opt['l'] as String, style: const TextStyle(fontWeight: FontWeight.w700)),
                      onSelected: (_) => widget.state.setAutoLockMinutes(m),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(icon: const Icon(Icons.lock_rounded, size: 18), label: const Text('এখনই লক করুন (Lock Now)'), onPressed: widget.onManualLock),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        // 3. Zero-Miss Notification Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [const Icon(Icons.notifications_active_rounded, color: AdminColors.gold), const SizedBox(width: 8), Expanded(child: Text(widget.state.t('জিরো-মিস নোটিফিকেশন (৩-স্তর)', 'Zero-Miss Notifications (3-Layer)'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)))]),
                const SizedBox(height: 8),
                const Text('• Layer 1: Native Android System Bar Alert + Sound (Active)\n• Layer 2: Firebase FCM Ready\n• Layer 3: Backup Telegram Bot Alert', style: TextStyle(fontSize: 12.5)),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  icon: const Icon(Icons.notifications_active),
                  label: const Text('ফোনে টেস্ট নোটিফিকেশন পাঠান'),
                  onPressed: () async {
                    await NativeAdminNotifier.requestPermission();
                    await NativeAdminNotifier.show('AB Telecom Admin Test 🔔', 'অভিনন্দন! আপনার ফোনের সিস্টেম নোটিফিকেশন চালু আছে।');
                    SystemSound.play(SystemSoundType.alert);
                  },
                ),
                SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Enable Telegram Backup Alert', style: TextStyle(fontWeight: FontWeight.w700)), value: _tgEnabled, onChanged: (v) => setState(() => _tgEnabled = v)),
                TextField(controller: _botTokenCtrl, decoration: const InputDecoration(labelText: 'Telegram Bot Token (@BotFather)', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(controller: _chatIdCtrl, decoration: const InputDecoration(labelText: 'Your Telegram Chat ID (@userinfobot)', border: OutlineInputBorder())),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: AdminColors.emerald, foregroundColor: Colors.white),
                        onPressed: () async {
                          await widget.api.updateSetting('notifications', {'telegramEnabled': _tgEnabled, 'telegramBotToken': _botTokenCtrl.text.trim(), 'telegramChatId': _chatIdCtrl.text.trim(), 'fcmEnabled': true});
                          if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Notification settings saved!')));
                        },
                        child: const Text('Save Alert'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          try {
                            final msg = await widget.api.testTelegram(_botTokenCtrl.text, _chatIdCtrl.text);
                            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: AdminColors.emerald));
                          } catch (e) {
                            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.api.extractError(e)), backgroundColor: Colors.red));
                          }
                        },
                        child: const Text('Test Telegram'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        // 4. Security & Preferences
        Card(
          child: Column(
            children: [
              SwitchListTile(
                secondary: const Icon(Icons.phonelink_lock_rounded, color: AdminColors.gold),
                title: Text(widget.state.t('অ্যাডমিন ডিভাইস লক (শুধু এই ফোন)', 'Admin Single-Device Lock')),
                value: _adminDeviceLock,
                onChanged: (v) async { await widget.api.updateAdminSecurity(deviceLock: v); setState(() => _adminDeviceLock = v); },
              ),
              ListTile(leading: const Icon(Icons.password_rounded, color: AdminColors.indigo), title: Text(widget.state.t('অ্যাডমিন নম্বর, পাসওয়ার্ড ও PIN বদলান', 'Change Admin Phone, Password & PIN')), trailing: const Icon(Icons.chevron_right), onTap: _updateCredentialsDialog),
              ListTile(leading: const Icon(Icons.language_rounded, color: AdminColors.emerald), title: Text(widget.state.isBangla ? 'ভাষা: বাংলা (Switch to EN)' : 'Language: English (বাংলায় দেখুন)'), onTap: () => widget.state.toggleLanguage()),
              ListTile(leading: Icon(widget.state.themeMode == ThemeMode.dark ? Icons.light_mode : Icons.dark_mode, color: AdminColors.gold), title: Text(widget.state.themeMode == ThemeMode.dark ? 'Switch to Light Mode' : 'Switch to Dark Mode'), onTap: () => widget.state.toggleTheme()),
              ListTile(leading: const Icon(Icons.logout_rounded, color: Colors.redAccent), title: Text(widget.state.t('নিরাপদ লগআউট', 'Secure Logout'), style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w800)), onTap: () async { await widget.api.logout(); widget.onLogout(); }),
            ],
          ),
        ),
      ],
    );
  }
}
