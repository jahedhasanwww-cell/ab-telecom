import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../core/admin_api.dart';
import '../core/admin_state.dart';
import '../widgets/admin_update_dialog.dart';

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
      final res = await Future.wait([widget.api.getAddBalanceRequests(from: from, to: to), widget.api.getAdminBalanceSends(from: from, to: to), widget.api.getSettings()]);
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
          ElevatedButton(onPressed: () async { await widget.api.updateSetting('gateways', {'bKash': bkCtrl.text.trim(), 'Nagad': ngCtrl.text.trim(), 'note': ntCtrl.text.trim()}); if (ctx.mounted) Navigator.pop(ctx); _load(); }, child: const Text('Save')),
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
          bottom: TabBar(labelColor: AdminColors.gold, unselectedLabelColor: Colors.white70, tabs: [Tab(text: widget.state.t('অ্যাড রিকোয়েস্ট', 'Add Requests')), Tab(text: widget.state.t('অ্যাডমিন সেন্ড লগ', 'Admin Sent Log'))]),
        ),
        floatingActionButton: FloatingActionButton.extended(backgroundColor: AdminColors.gold, foregroundColor: AdminColors.navy, icon: const Icon(Icons.send_rounded), label: const Text('Send Balance', style: TextStyle(fontWeight: FontWeight.w800)), onPressed: _adminSendDialog),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  if (_dateRange != null)
                    Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), color: AdminColors.indigo.withAlpha(35), child: Row(children: [Expanded(child: Text('${_fmtDate(_dateRange!.start)} → ${_fmtDate(_dateRange!.end)}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700))), TextButton(onPressed: () { setState(() => _dateRange = null); _load(); }, child: const Text('Clear'))])),
                  Expanded(
                    child: TabBarView(
                      children: [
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
                                            Text('Status: ${r['status']} • ${formatDhakaTime(r['created_at'])}', style: TextStyle(color: pending ? Colors.orange : AdminColors.emerald, fontWeight: FontWeight.w700, fontSize: 12)),
                                            if (pending) ...[
                                              const SizedBox(height: 10),
                                              Row(children: [Expanded(child: ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: AdminColors.emerald, foregroundColor: Colors.white), onPressed: () => _approveDialog(r), child: const Text('Approve (PIN)'))), const SizedBox(width: 10), Expanded(child: OutlinedButton(style: OutlinedButton.styleFrom(foregroundColor: Colors.redAccent), onPressed: () async { await widget.api.cancelAddBalance(r['id'].toString(), 'Invalid TrxID'); _load(); }, child: const Text('Reject')))]),
                                            ],
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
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
                                        subtitle: Text('${s['trnx_note'] ?? ''}\n${formatDhakaTime(s['created_at'])}'),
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
    try { _plans = await widget.api.getMemberships(); } catch (_) {}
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
                        Row(children: [CircleAvatar(backgroundColor: AdminColors.indigo, child: Icon(isPro ? Icons.diamond_rounded : Icons.workspace_premium_rounded, color: AdminColors.gold)), const SizedBox(width: 12), Expanded(child: Text('${p['title']} (Fee: ${widget.state.bdt(p['price_minor'])})', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16))), ElevatedButton(onPressed: () => _editPlan(p), child: const Text('Edit'))]),
                        const Divider(height: 18),
                        Text('• Recharge: ${toDoubleSafe(p['recharge_commission_pct'])}%  |  bKash/Nagad: ${toDoubleSafe(p['mbanking_commission_pct'])}%'),
                        Text('• Offer: ${toDoubleSafe(p['offer_commission_pct'])}% (+${widget.state.bdt(p['offer_extra_discount_minor'])} flat)  |  My Shop: ${toDoubleSafe(p['shop_commission_pct'])}%'),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

// Notice & Helpline (WITH FULL NOTICE EDIT & ACTIVE TOGGLE!)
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

  void _noticeDialog({Map<String, dynamic>? existing}) {
    final tCtrl = TextEditingController(text: existing?['title']?.toString() ?? 'জরুরি নোটিশ | AB Telecom');
    final bCtrl = TextEditingController(text: existing?['body']?.toString() ?? '');
    bool active = existing == null ? true : existing['is_active'] == true;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text(existing == null ? 'নতুন পপআপ নোটিশ যোগ করুন' : 'নোটিশ এডিট করুন'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: tCtrl, decoration: const InputDecoration(labelText: 'Title', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(controller: bCtrl, maxLines: 5, decoration: const InputDecoration(labelText: 'Notice Message (বাংলা / Emoji)', border: OutlineInputBorder())),
                if (existing != null) SwitchListTile(title: const Text('Active (ইউজার দেখবে)'), value: active, onChanged: (v) => setS(() => active = v)),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                if (existing == null) {
                  await widget.api.createNotice(tCtrl.text.trim(), bCtrl.text.trim());
                } else {
                  await widget.api.updateNotice(existing['id'].toString(), {'title': tCtrl.text.trim(), 'body': bCtrl.text.trim(), 'isActive': active});
                }
                if (ctx.mounted) Navigator.pop(ctx);
                _load();
              },
              child: Text(existing == null ? 'Publish' : 'Update Notice'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.state.t('নোটিশ ও হেল্পলাইন', 'Notice & Helpline')), backgroundColor: AdminColors.navy, foregroundColor: Colors.white),
      floatingActionButton: FloatingActionButton.extended(backgroundColor: AdminColors.gold, foregroundColor: AdminColors.navy, icon: const Icon(Icons.campaign), label: const Text('Add Notice', style: TextStyle(fontWeight: FontWeight.w800)), onPressed: () => _noticeDialog()),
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
                ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: AdminColors.emerald, foregroundColor: Colors.white), onPressed: () async { await widget.api.updateSetting('helpline', {'whatsapp': _waCtrl.text.trim(), 'telegram': _tgCtrl.text.trim(), 'facebook': _fbCtrl.text.trim(), 'phone': _phCtrl.text.trim()}); if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Helpline saved!'))); }, child: const Text('Save Helpline Links')),
                const Divider(height: 30),
                const Text('Popup Notices (Edit / Delete)', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 10),
                ..._notices.map((raw) {
                  final n = Map<String, dynamic>.from(raw);
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      title: Text(n['title']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text('${n['is_active'] == true ? "Active" : "Hidden"} • ${n['body'] ?? ''}', maxLines: 3, overflow: TextOverflow.ellipsis),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(icon: const Icon(Icons.edit_rounded, color: AdminColors.gold), onPressed: () => _noticeDialog(existing: n)),
                          IconButton(icon: const Icon(Icons.delete_outline, color: Colors.redAccent), onPressed: () async { await widget.api.deleteNotice(n['id'].toString()); _load(); }),
                        ],
                      ),
                    ),
                  );
                }),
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
    try { final res = await Future.wait([widget.api.getDevices(), widget.api.getAuditLogs()]); _devices = res[0]; _logs = res[1]; } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(title: Text(widget.state.t('ডিভাইস ও অডিট লগ', 'Devices & Audit')), backgroundColor: AdminColors.navy, foregroundColor: Colors.white, bottom: const TabBar(labelColor: AdminColors.gold, unselectedLabelColor: Colors.white70, tabs: [Tab(text: 'User Devices'), Tab(text: 'Audit Logs')])),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  ListView.builder(padding: const EdgeInsets.all(14), itemCount: _devices.length, itemBuilder: (_, i) { final d = _devices[i]; return Card(child: ListTile(leading: const Icon(Icons.smartphone_rounded, color: AdminColors.gold), title: Text('${d['full_name']} (${d['phone']})'), subtitle: Text('${d['device_name']} • IP: ${d['last_ip']}'), trailing: TextButton(onPressed: () async { await widget.api.updateUser(d['user_id'].toString(), {'resetDeviceLock': true, 'unlock': true}); if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Device Lock reset & Account unlocked!'))); }, child: const Text('Reset Lock')))); }),
                  ListView.builder(padding: const EdgeInsets.all(14), itemCount: _logs.length, itemBuilder: (_, i) { final l = _logs[i]; return Card(child: ListTile(leading: const Icon(Icons.security_rounded, color: AdminColors.emerald), title: Text(l['action']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)), subtitle: Text('${l['target_type']}: ${l['target_id']}\n${formatDhakaTime(l['created_at'])}'))); }),
                ],
              ),
      ),
    );
  }
}

// Users Manager Tab (Search + Filter Chips + Per-User Minus Balance Toggle & Limit + Full History!)
class UsersManagerTab extends StatefulWidget {
  final AdminApi api;
  final AdminState state;
  final String initialFilter;
  const UsersManagerTab({super.key, required this.api, required this.state, this.initialFilter = 'ALL'});

  @override
  State<UsersManagerTab> createState() => UsersManagerTabState();
}

class UsersManagerTabState extends State<UsersManagerTab> {
  Future<void> reload() => _load();
  List<dynamic> _users = [];
  bool _loading = true;
  String _search = '';
  String _filter = 'ALL';

  @override
  void initState() {
    super.initState();
    _filter = widget.initialFilter;
    _load();
  }

  @override
  void didUpdateWidget(covariant UsersManagerTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialFilter != widget.initialFilter) {
      setState(() => _filter = widget.initialFilter);
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try { _users = await widget.api.getUsers(); } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  void _editUserDialog(Map<String, dynamic> u) {
    final nameCtrl = TextEditingController(text: u['full_name']?.toString() ?? '');
    final phoneCtrl = TextEditingController(text: u['phone']?.toString() ?? '');
    final passCtrl = TextEditingController();
    final pinCtrl = TextEditingController();
    bool allowMinus = u['allow_minus_balance'] == true;
    final limitCtrl = TextEditingController(text: (toDoubleSafe(u['minus_limit_minor']) / 100).toStringAsFixed(0));

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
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
                const Divider(height: 20),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('মাইনাস ব্যালেন্স অনুমতি (Allow Minus)', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                  subtitle: const Text('চালু থাকলে ব্যালেন্স ০ হলেও লেনদেন করতে পারবে'),
                  value: allowMinus,
                  onChanged: (v) => setS(() => allowMinus = v),
                ),
                if (allowMinus)
                  TextField(
                    controller: limitCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'সর্বোচ্চ মাইনাস লিমিট (৳) (০ = আনলিমিটেড)', border: OutlineInputBorder()),
                  ),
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
                    'allowMinusBalance': allowMinus,
                    'minusLimitMinor': ((double.tryParse(limitCtrl.text.trim()) ?? 0) * 100).round(),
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
      ),
    );
  }

  void _addUserDialog() {
    final name = TextEditingController();
    final phone = TextEditingController();
    final pass = TextEditingController(text: 'User@123456');
    final pin = TextEditingController(text: '1234');
    final limitCtrl = TextEditingController(text: '5000');
    String level = 'PREMIUM';
    bool allowMinus = false;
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
                TextField(controller: phone, keyboardType: TextInputType.phone, maxLength: 11, decoration: const InputDecoration(labelText: '১১ ডিজিট মোবাইল নম্বর', border: OutlineInputBorder())),
                const SizedBox(height: 8),
                TextField(controller: pass, decoration: const InputDecoration(labelText: 'Password', border: OutlineInputBorder())),
                const SizedBox(height: 8),
                TextField(controller: pin, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'PIN', border: OutlineInputBorder())),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(value: level, decoration: const InputDecoration(labelText: 'Membership', border: OutlineInputBorder()), items: ['PREMIUM', 'PRO'].map((l) => DropdownMenuItem(value: l, child: Text(l))).toList(), onChanged: (v) => setS(() => level = v ?? 'PREMIUM')),
                SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Allow Minus Balance'), value: allowMinus, onChanged: (v) => setS(() => allowMinus = v)),
                if (allowMinus) TextField(controller: limitCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Max Minus Limit (৳)', border: OutlineInputBorder())),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                try {
                  await widget.api.createUser({
                    'fullName': name.text.trim(),
                    'phone': phone.text.trim(),
                    'password': pass.text,
                    'pin': pin.text.trim(),
                    'membershipLevel': level,
                    'allowMinusBalance': allowMinus,
                    'minusLimitMinor': ((double.tryParse(limitCtrl.text.trim()) ?? 0) * 100).round(),
                  });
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
    final filtered = _users.where((raw) {
      final u = Map<String, dynamic>.from(raw);
      final q = _search.trim().toLowerCase();
      if (q.isNotEmpty) {
        final match = (u['full_name']?.toString().toLowerCase().contains(q) ?? false) || (u['phone']?.toString().toLowerCase().contains(q) ?? false);
        if (!match) return false;
      }
      final bal = toIntSafe(u['balance_minor']);
      if (_filter == 'PRO') return u['membership_level'] == 'PRO';
      if (_filter == 'PREMIUM') return u['membership_level'] == 'PREMIUM';
      if (_filter == 'MINUS') return bal < 0 || u['allow_minus_balance'] == true;
      if (_filter == 'LOCKED') return u['locked_until'] != null;
      if (_filter == 'SUSPENDED') return u['is_active'] == false;
      return true;
    }).toList();

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(backgroundColor: AdminColors.gold, foregroundColor: AdminColors.navy, icon: const Icon(Icons.person_add_rounded), label: const Text('Add User', style: TextStyle(fontWeight: FontWeight.w800)), onPressed: _addUserDialog),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
            child: TextField(
              onChanged: (v) => setState(() => _search = v),
              decoration: InputDecoration(hintText: widget.state.t('নাম বা মোবাইল নম্বর খুঁজুন...', 'Search name or phone...'), prefixIcon: const Icon(Icons.search_rounded), isDense: true, filled: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none)),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: ['ALL', 'PRO', 'PREMIUM', 'MINUS', 'LOCKED', 'SUSPENDED'].map((f) {
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    selected: _filter == f,
                    label: Text(f == 'MINUS' ? 'Minus / Due' : f, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                    onSelected: (_) => setState(() => _filter = f),
                  ),
                );
              }).toList(),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                    ? const Center(child: Text('কোনো ইউজার পাওয়া যায়নি'))
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(14, 6, 14, 80),
                          itemCount: filtered.length,
                          itemBuilder: (_, i) {
                            final u = Map<String, dynamic>.from(filtered[i]);
                            final isPro = u['membership_level'] == 'PRO';
                            final locked = u['locked_until'] != null;
                            final balMinor = toIntSafe(u['balance_minor']);
                            final allowMinus = u['allow_minus_balance'] == true;
                            final minusLim = toIntSafe(u['minus_limit_minor']);
                            return Card(
                              margin: const EdgeInsets.only(bottom: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: balMinor < 0 ? Colors.redAccent : AdminColors.cardBorder(context))),
                              child: ListTile(
                                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => UserDetailHistoryScreen(api: widget.api, state: widget.state, userId: u['id'].toString(), userName: u['full_name']?.toString() ?? 'User'))),
                                leading: CircleAvatar(backgroundColor: balMinor < 0 ? Colors.redAccent : AdminColors.indigo, child: Icon(isPro ? Icons.diamond_rounded : Icons.workspace_premium_rounded, color: AdminColors.gold, size: 20)),
                                title: Text('${u['full_name']} (${u['phone'] ?? u['email']})', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Balance: ${widget.state.bdt(balMinor)} • Coin: ${toIntSafe(u['coin_balance'])} • ${u['membership_level']}${locked ? " • LOCKED" : ""}',
                                      style: TextStyle(color: balMinor < 0 ? Colors.redAccent : null, fontWeight: balMinor < 0 ? FontWeight.w800 : FontWeight.normal, fontSize: 12.5),
                                    ),
                                    if (allowMinus)
                                      Text('মাইনাস অনুমতি: চালু (লিমিট: ${minusLim > 0 ? widget.state.bdt(minusLim) : "Unlimited"})', style: const TextStyle(color: Colors.amberAccent, fontSize: 11.5, fontWeight: FontWeight.w700)),
                                  ],
                                ),
                                trailing: PopupMenuButton<String>(
                                  onSelected: (act) async {
                                    if (act == 'EDIT') { _editUserDialog(u); return; }
                                    if (act == 'PRO' || act == 'PREMIUM') await widget.api.updateUser(u['id'].toString(), {'membershipLevel': act});
                                    if (act == 'UNLOCK') await widget.api.updateUser(u['id'].toString(), {'unlock': true, 'resetDeviceLock': true, 'isActive': true});
                                    if (act == 'SUSPEND') await widget.api.updateUser(u['id'].toString(), {'isActive': u['is_active'] != true});
                                    _load();
                                  },
                                  itemBuilder: (_) => [
                                    const PopupMenuItem(value: 'EDIT', child: Text('Edit / Minus Limit / Password')),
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
          ),
        ],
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
      _data = await widget.api.getUserHistory(widget.userId, from: _dateRange != null ? _fmtDate(_dateRange!.start) : null, to: _dateRange != null ? _fmtDate(_dateRange!.end) : null);
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final u = _data['user'] is Map ? Map<String, dynamic>.from(_data['user']) : {};
    final history = _data['history'] is List ? List<dynamic>.from(_data['history']) : [];
    final bal = toIntSafe(u['balance_minor']);
    return Scaffold(
      appBar: AppBar(title: Text('${widget.userName} — History'), backgroundColor: AdminColors.navy, foregroundColor: Colors.white, actions: [IconButton(tooltip: 'Date Filter', icon: Icon(Icons.date_range_rounded, color: _dateRange != null ? AdminColors.gold : null), onPressed: _pickDates)]),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                if (_dateRange != null)
                  Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), color: AdminColors.indigo.withAlpha(35), child: Row(children: [Expanded(child: Text('${_fmtDate(_dateRange!.start)} → ${_fmtDate(_dateRange!.end)}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700))), TextButton(onPressed: () { setState(() => _dateRange = null); _load(); }, child: const Text('Clear'))])),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      _miniBox(bal < 0 ? 'মাইনাস বাকি' : 'বর্তমান ব্যালেন্স', widget.state.bdt(bal), bal < 0 ? Colors.redAccent : AdminColors.indigo),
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
                              final dt = formatDhakaTime(h['created_at']);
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

  Widget _miniBox(String label, String val, Color c) => Expanded(child: Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: c.withAlpha(36), borderRadius: BorderRadius.circular(12), border: Border.all(color: c)), child: Column(children: [Text(label, style: const TextStyle(fontSize: 10.5), textAlign: TextAlign.center), const SizedBox(height: 4), FittedBox(child: Text(val, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14)))])));
}

// CLEANLY ORGANIZED 4-SECTION ADMIN SETTINGS TAB (v7: Kill-Switch, Limits, Auto Telegram Backup, Biometric, FLAG_SECURE & Logout All!)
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
  final _brandNameCtrl = TextEditingController(text: 'AB Telecom');
  final _brandLogoCtrl = TextEditingController();
  final _botTokenCtrl = TextEditingController();
  final _chatIdCtrl = TextEditingController();
  final _coinRateCtrl = TextEditingController(text: '1.0');
  final _minCoinsCtrl = TextEditingController(text: '50');
  final _maintMsgCtrl = TextEditingController(text: 'সার্ভার রক্ষণাবেক্ষণের কাজ চলছে। কিছুক্ষণ পর আবার চেষ্টা করুন।');
  final _maxRechCtrl = TextEditingController(text: '5000');
  final _maxMbankCtrl = TextEditingController(text: '25000');
  final _maxTransCtrl = TextEditingController(text: '50000');
  final _dailyLimCtrl = TextEditingController(text: '100000');

  bool _tgEnabled = false;
  bool _adminDeviceLock = false;
  bool _maintenanceMode = false;
  bool _autoDailyBackup = true;
  bool _secAlertsTg = true;
  bool _loading = true;
  bool _backupBusy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await Future.wait([widget.api.getSettings(), widget.api.getMe()]);
      final st = res[0];
      final br = st['branding'] ?? {};
      _brandNameCtrl.text = br['appName']?.toString() ?? 'AB Telecom';
      _brandLogoCtrl.text = br['logoUrl']?.toString() ?? '';
      final notif = st['notifications'] ?? {};
      _tgEnabled = notif['telegramEnabled'] == true;
      _botTokenCtrl.text = notif['telegramBotToken']?.toString() ?? '';
      _chatIdCtrl.text = notif['telegramChatId']?.toString() ?? '';
      final coin = st['coin_settings'] ?? {};
      _coinRateCtrl.text = '${toDoubleSafe(coin['coinRateBdt'], 1.0)}';
      _minCoinsCtrl.text = '${toIntSafe(coin['minWithdrawCoins'], 50)}';
      final sec = st['security_controls'] ?? {};
      _maintenanceMode = sec['maintenanceMode'] == true;
      _maintMsgCtrl.text = sec['maintenanceMessage']?.toString() ?? 'সার্ভার রক্ষণাবেক্ষণের কাজ চলছে। কিছুক্ষণ পর আবার চেষ্টা করুন।';
      _maxRechCtrl.text = (toDoubleSafe(sec['maxRechargeMinor'], 500000) / 100).toStringAsFixed(0);
      _maxMbankCtrl.text = (toDoubleSafe(sec['maxMbankingMinor'], 2500000) / 100).toStringAsFixed(0);
      _maxTransCtrl.text = (toDoubleSafe(sec['maxTransferMinor'], 5000000) / 100).toStringAsFixed(0);
      _dailyLimCtrl.text = (toDoubleSafe(sec['dailyUserLimitMinor'], 10000000) / 100).toStringAsFixed(0);
      _autoDailyBackup = sec['autoDailyTelegramBackup'] != false;
      _secAlertsTg = sec['securityAlertsTelegram'] != false;
      _adminDeviceLock = (res[1])['deviceLock'] == true;
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _saveSecurityControls() async {
    try {
      await widget.api.updateSetting('security_controls', {
        'maintenanceMode': _maintenanceMode,
        'maintenanceMessage': _maintMsgCtrl.text.trim(),
        'maxRechargeMinor': ((double.tryParse(_maxRechCtrl.text.trim()) ?? 5000) * 100).round(),
        'maxMbankingMinor': ((double.tryParse(_maxMbankCtrl.text.trim()) ?? 25000) * 100).round(),
        'maxTransferMinor': ((double.tryParse(_maxTransCtrl.text.trim()) ?? 50000) * 100).round(),
        'dailyUserLimitMinor': ((double.tryParse(_dailyLimCtrl.text.trim()) ?? 100000) * 100).round(),
        'autoDailyTelegramBackup': _autoDailyBackup,
        'securityAlertsTelegram': _secAlertsTg,
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('সিকিউরিটি ও লিমিট সেটিংস সেভ হয়েছে ✅'), backgroundColor: AdminColors.emerald));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.api.extractError(e)), backgroundColor: Colors.red));
    }
  }

  Future<void> _exportBackup() async {
    setState(() => _backupBusy = true);
    try {
      final data = await widget.api.exportBackup();
      final jsonStr = const JsonEncoder.withIndent('  ').convert(data);
      final now = DateTime.now();
      final ts = '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}';
      final fileName = 'ab_telecom_backup_$ts.json';

      await Clipboard.setData(ClipboardData(text: jsonStr));
      final savedPath = await NativeAdminUpdater.saveBackupFile(fileName, jsonStr);
      final counts = data['counts'] is Map ? Map<String, dynamic>.from(data['counts']) : {};
      final kb = (jsonStr.length / 1024).toStringAsFixed(1);

      if (mounted) {
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('সম্পূর্ণ ব্যাকআপ সফল ✅'),
            content: Text(
              'সাইজ: $kb KB\n'
              'ইউজার: ${counts['users'] ?? 0} | অফার: ${counts['offers'] ?? 0} | শপ: ${counts['products'] ?? 0} | অর্ডার: ${counts['orders'] ?? 0}\n\n'
              '${savedPath != null ? "ফোনে সেভ হয়েছে:\n$savedPath\n\n" : ""}'
              'সম্পূর্ণ ব্যাকআপটি আপনার ক্লিপবোর্ডেও কপি করা হয়েছে।',
            ),
            actions: [ElevatedButton(onPressed: () => Navigator.pop(ctx), child: const Text('ঠিক আছে'))],
          ),
        );
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.api.extractError(e)), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  Future<void> _sendBackupTelegram() async {
    setState(() => _backupBusy = true);
    try {
      final msg = await widget.api.sendBackupToTelegramNow();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: AdminColors.emerald));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.api.extractError(e)), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  void _openRestoreDialog() {
    final jsonCtrl = TextEditingController();
    final pinCtrl = TextEditingController();
    bool restoring = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('ব্যাকআপ রিস্টোর করুন (Restore Data)'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('আগে সেভ করা ব্যাকআপ .json ফাইলটি সিলেক্ট করুন অথবা ক্লিপবোর্ড থেকে পেস্ট করুন:', style: TextStyle(fontSize: 12.5)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.folder_open_rounded, size: 17), label: const Text('ফাইল (.json)', style: TextStyle(fontSize: 12)), onPressed: () async { final picked = await NativeAdminUpdater.pickBackupFile(); if (picked != null && picked.isNotEmpty) setS(() => jsonCtrl.text = picked); })),
                    const SizedBox(width: 8),
                    Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.content_paste_rounded, size: 17), label: const Text('পেস্ট করুন', style: TextStyle(fontSize: 12)), onPressed: () async { final clip = await Clipboard.getData(Clipboard.kTextPlain); if (clip?.text != null && clip!.text!.isNotEmpty) setS(() => jsonCtrl.text = clip.text!); })),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(controller: jsonCtrl, maxLines: 4, decoration: const InputDecoration(labelText: 'Backup JSON ডেটা', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(controller: pinCtrl, obscureText: true, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'নিরাপত্তার জন্য অ্যাডমিন PIN দিন *', border: OutlineInputBorder())),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: restoring ? null : () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: AdminColors.emerald, foregroundColor: Colors.white),
              icon: const Icon(Icons.restore_rounded, size: 18),
              onPressed: restoring
                  ? null
                  : () async {
                      final raw = jsonCtrl.text.trim();
                      if (raw.isEmpty || pinCtrl.text.trim().length < 4) {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('সঠিক ব্যাকআপ JSON এবং অ্যাডমিন PIN দিন'), backgroundColor: Colors.red));
                        return;
                      }
                      Map<String, dynamic> parsed;
                      try { parsed = Map<String, dynamic>.from(jsonDecode(raw) as Map); } catch (_) {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('JSON ফরম্যাট সঠিক নয়!'), backgroundColor: Colors.red));
                        return;
                      }
                      setS(() => restoring = true);
                      try {
                        final msg = await widget.api.restoreBackup(parsed, pinCtrl.text.trim());
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: AdminColors.emerald, duration: const Duration(seconds: 5)));
                        _load();
                      } catch (e) {
                        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.api.extractError(e)), backgroundColor: Colors.red));
                      } finally {
                        if (ctx.mounted) setS(() => restoring = false);
                      }
                    },
              label: restoring ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : const Text('Restore Now'),
            ),
          ],
        ),
      ),
    );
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
      padding: const EdgeInsets.all(14),
      children: [
        // SECTION 1: EMERGENCY KILL-SWITCH & FRAUD LIMITS
        _sectionCard(
          icon: Icons.gpp_good_rounded,
          title: widget.state.t('১. ফ্রড কন্ট্রোল, লিমিট ও মেইনটেন্যান্স', '1. Fraud Control, Limits & Kill-Switch'),
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(widget.state.t('মেইনটেন্যান্স মোড (Emergency Kill-Switch)', 'Maintenance Mode (Pause All Orders)'), style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.redAccent)),
              subtitle: const Text('চালু করলে সব ইউজারের নতুন লেনদেন সাময়িকভাবে বন্ধ থাকবে'),
              value: _maintenanceMode,
              activeColor: Colors.redAccent,
              onChanged: (v) async { setState(() => _maintenanceMode = v); await _saveSecurityControls(); },
            ),
            TextField(controller: _maintMsgCtrl, decoration: const InputDecoration(labelText: 'Maintenance Notice Message', border: OutlineInputBorder())),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: TextField(controller: _maxRechCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Max Recharge (৳)', border: OutlineInputBorder()))),
                const SizedBox(width: 8),
                Expanded(child: TextField(controller: _maxMbankCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Max bKash/Nagad (৳)', border: OutlineInputBorder()))),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: TextField(controller: _maxTransCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Max Transfer (৳)', border: OutlineInputBorder()))),
                const SizedBox(width: 8),
                Expanded(child: TextField(controller: _dailyLimCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Daily User Limit (৳)', border: OutlineInputBorder()))),
              ],
            ),
            const SizedBox(height: 8),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('দৈনিক অটো টেলিগ্রাম ব্যাকআপ', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)), value: _autoDailyBackup, onChanged: (v) => setState(() => _autoDailyBackup = v)),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('সন্দেহজনক কার্যকলাপ টেলিগ্রাম অ্যালার্ট', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)), value: _secAlertsTg, onChanged: (v) => setState(() => _secAlertsTg = v)),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: AdminColors.emerald, foregroundColor: Colors.white),
                icon: const Icon(Icons.save_rounded, size: 18),
                label: const Text('Save Fraud & Limit Controls', style: TextStyle(fontWeight: FontWeight.w800)),
                onPressed: _saveSecurityControls,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // SECTION 2: APP BRANDING & DIRECT IN-APP AUTO-UPDATE
        _sectionCard(
          icon: Icons.palette_rounded,
          title: widget.state.t('২. ব্র্যান্ডিং ও ডিরেক্ট অটো-আপডেট', '2. Branding & Direct Auto-Update'),
          children: [
            if (_brandLogoCtrl.text.trim().isNotEmpty)
              Center(child: Padding(padding: const EdgeInsets.only(bottom: 10), child: ClipOval(child: SizedBox(width: 68, height: 68, child: buildAdminDynamicImage(_brandLogoCtrl.text, fit: BoxFit.cover))))),
            TextField(controller: _brandNameCtrl, decoration: const InputDecoration(labelText: 'User App Name (যেমন: AB Telecom)', border: OutlineInputBorder())),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.photo_library_rounded, size: 17), label: const Text('গ্যালারি থেকে লোগো'), onPressed: () async { final u = await pickImageAsDataUri(ImageSource.gallery); if (u != null) setState(() => _brandLogoCtrl.text = u); })),
                const SizedBox(width: 8),
                OutlinedButton(onPressed: () => setState(() => _brandLogoCtrl.clear()), child: const Text('Reset Logo')),
              ],
            ),
            const SizedBox(height: 8),
            TextField(controller: _brandLogoCtrl, decoration: const InputDecoration(labelText: 'অথবা Logo Image URL (ঐচ্ছিক)', border: OutlineInputBorder())),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: AdminColors.brightBlue, foregroundColor: Colors.white),
                onPressed: () async {
                  await widget.api.updateSetting('branding', {'appName': _brandNameCtrl.text.trim(), 'logoUrl': _brandLogoCtrl.text.trim()});
                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ইউজার অ্যাপের নাম ও লোগো আপডেট হয়েছে!'), backgroundColor: AdminColors.emerald));
                },
                child: const Text('Save App Name & Logo', style: TextStyle(fontWeight: FontWeight.w800)),
              ),
            ),
            const Divider(height: 22),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: AdminColors.emerald, foregroundColor: Colors.white),
              icon: const Icon(Icons.system_update_rounded, size: 19),
              label: const Text('Check for Admin Update (v$kAdminVersion)', style: TextStyle(fontWeight: FontWeight.w800)),
              onPressed: () => showDialog(context: context, barrierDismissible: false, builder: (_) => AdminInAppUpdateDialog(api: widget.api, state: widget.state)),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // SECTION 3: NOTIFICATIONS, COIN RATE & BACKUP/RESTORE
        _sectionCard(
          icon: Icons.cloud_sync_rounded,
          title: widget.state.t('৩. অ্যালার্ট, কয়েন রেট, ব্যাকআপ ও রিস্টোর', '3. Alerts, Coin Rate & Backup/Restore'),
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('ব্যাকগ্রাউন্ড / অফলাইন অ্যালার্ট সার্ভিস', style: TextStyle(fontWeight: FontWeight.w700)),
              value: widget.state.bgAlertsEnabled,
              onChanged: (v) async {
                await widget.state.setBgAlertsEnabled(v);
                if (v) { await NativeAdminNotifier.startBackgroundService(AdminApi.baseUrl, widget.api.token); } else { await NativeAdminNotifier.stopBackgroundService(); }
              },
            ),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Telegram Bot (Alerts + Auto Backup)', style: TextStyle(fontWeight: FontWeight.w700)), value: _tgEnabled, onChanged: (v) => setState(() => _tgEnabled = v)),
            TextField(controller: _botTokenCtrl, decoration: const InputDecoration(labelText: 'Telegram Bot Token (@BotFather)', border: OutlineInputBorder())),
            const SizedBox(height: 8),
            TextField(controller: _chatIdCtrl, decoration: const InputDecoration(labelText: 'Telegram Chat ID (@userinfobot)', border: OutlineInputBorder())),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: AdminColors.emerald, foregroundColor: Colors.white), onPressed: () async { await widget.api.updateSetting('notifications', {'telegramEnabled': _tgEnabled, 'telegramBotToken': _botTokenCtrl.text.trim(), 'telegramChatId': _chatIdCtrl.text.trim(), 'fcmEnabled': true}); if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved!'))); }, child: const Text('Save Alert'))),
                const SizedBox(width: 8),
                Expanded(child: OutlinedButton(onPressed: () async { try { final msg = await widget.api.testTelegram(_botTokenCtrl.text, _chatIdCtrl.text); if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: AdminColors.emerald)); } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.api.extractError(e)), backgroundColor: Colors.red)); } }, child: const Text('Test Telegram'))),
              ],
            ),
            const Divider(height: 22),
            Row(
              children: [
                Expanded(child: TextField(controller: _coinRateCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: '1 Coin = ৳?', border: OutlineInputBorder()))),
                const SizedBox(width: 8),
                Expanded(child: TextField(controller: _minCoinsCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Min Withdraw Coins', border: OutlineInputBorder()))),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(width: double.infinity, child: ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: AdminColors.gold, foregroundColor: AdminColors.navy), onPressed: () async { await widget.api.updateSetting('coin_settings', {'coinRateBdt': double.tryParse(_coinRateCtrl.text.trim()) ?? 1.0, 'minWithdrawCoins': int.tryParse(_minCoinsCtrl.text.trim()) ?? 50}); if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Coin Rate saved!'), backgroundColor: AdminColors.emerald)); }, child: const Text('Save Coin Rate', style: TextStyle(fontWeight: FontWeight.w800)))),
            const Divider(height: 22),
            Row(
              children: [
                Expanded(child: ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: AdminColors.brightBlue, foregroundColor: Colors.white), icon: const Icon(Icons.backup_rounded, size: 17), label: const Text('ফোনে ব্যাকআপ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)), onPressed: _backupBusy ? null : _exportBackup)),
                const SizedBox(width: 8),
                Expanded(child: ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: AdminColors.emerald, foregroundColor: Colors.white), icon: const Icon(Icons.restore_rounded, size: 17), label: const Text('রিস্টোর', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)), onPressed: _openRestoreDialog)),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(icon: const Icon(Icons.send_rounded, size: 17), label: const Text('এখনই টেলিগ্রামে ব্যাকআপ ফাইল পাঠান'), onPressed: _backupBusy ? null : _sendBackupTelegram),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // SECTION 4: BIOMETRIC, FLAG_SECURE, PIN LOCK & LOGOUT ALL
        _sectionCard(
          icon: Icons.security_rounded,
          title: widget.state.t('৪. বায়োমেট্রিক, স্ক্রিন-প্রোটেকশন ও লগইন', '4. Biometric, Screen Lock & Sessions'),
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.fingerprint_rounded, color: AdminColors.gold),
              title: const Text('ফিঙ্গারপ্রিন্ট / বায়োমেট্রিক আনলক', style: TextStyle(fontWeight: FontWeight.w700)),
              value: widget.state.biometricEnabled,
              onChanged: (v) => widget.state.setBiometricEnabled(v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.no_photography_rounded, color: Colors.redAccent),
              title: const Text('স্ক্রিনশট ও স্ক্রিন-রেকর্ডিং ব্লক (FLAG_SECURE)', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: const Text('চালু থাকলে অ্যাডমিন অ্যাপের স্ক্রিনশট নেওয়া যাবে না'),
              value: widget.state.screenshotBlockEnabled,
              onChanged: (v) => widget.state.setScreenshotBlockEnabled(v),
            ),
            const Divider(height: 18),
            Text(widget.state.t('অ্যাডমিন PIN অটো-লক টাইমার', 'Admin PIN Auto-Lock Timer'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [{'m': 0, 'l': 'অফ (Off)'}, {'m': 5, 'l': '৫ মিনিট'}, {'m': 15, 'l': '১৫ মিনিট'}, {'m': 30, 'l': '৩০ মিনিট'}].map((opt) {
                final m = opt['m'] as int;
                return ChoiceChip(selected: widget.state.autoLockMinutes == m, label: Text(opt['l'] as String, style: const TextStyle(fontWeight: FontWeight.w700)), onSelected: (_) => widget.state.setAutoLockMinutes(m));
              }).toList(),
            ),
            const SizedBox(height: 6),
            OutlinedButton.icon(icon: const Icon(Icons.lock_rounded, size: 17), label: const Text('এখনই লক করুন (Lock Now)'), onPressed: widget.onManualLock),
            const Divider(height: 20),
            SwitchListTile(contentPadding: EdgeInsets.zero, secondary: const Icon(Icons.phonelink_lock_rounded, color: AdminColors.gold), title: Text(widget.state.t('অ্যাডমিন ডিভাইস লক (শুধু এই ফোন)', 'Admin Single-Device Lock')), value: _adminDeviceLock, onChanged: (v) async { await widget.api.updateAdminSecurity(deviceLock: v); setState(() => _adminDeviceLock = v); }),
            ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.password_rounded, color: AdminColors.indigo), title: Text(widget.state.t('অ্যাডমিন নম্বর, পাসওয়ার্ড ও PIN বদলান', 'Change Admin Phone, Password & PIN')), trailing: const Icon(Icons.chevron_right), onTap: _updateCredentialsDialog),
            ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.language_rounded, color: AdminColors.emerald), title: Text(widget.state.isBangla ? 'ভাষা: বাংলা (Switch to EN)' : 'Language: English (বাংলায় দেখুন)'), onTap: () => widget.state.toggleLanguage()),
            ListTile(contentPadding: EdgeInsets.zero, leading: Icon(widget.state.themeMode == ThemeMode.dark ? Icons.light_mode : Icons.dark_mode, color: AdminColors.gold), title: Text(widget.state.themeMode == ThemeMode.dark ? 'Switch to Light Mode' : 'Switch to Dark Mode'), onTap: () => widget.state.toggleTheme()),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.phonelink_erase_rounded, color: Colors.deepOrange),
              title: Text(widget.state.t('সব ডিভাইস থেকে লগআউট (Revoke All)', 'Logout All Devices'), style: const TextStyle(color: Colors.deepOrange, fontWeight: FontWeight.w800)),
              onTap: () async {
                try {
                  await NativeAdminNotifier.stopBackgroundService();
                  final msg = await widget.api.logoutAllDevices();
                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
                  widget.onLogout();
                } catch (e) {
                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.api.extractError(e)), backgroundColor: Colors.red));
                }
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.logout_rounded, color: Colors.redAccent),
              title: Text(widget.state.t('নিরাপদ লগআউট', 'Secure Logout'), style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w800)),
              onTap: () async {
                await NativeAdminNotifier.stopBackgroundService();
                await widget.api.logout();
                widget.onLogout();
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _sectionCard({required IconData icon, required String title, required List<Widget> children}) {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: AdminColors.cardBorder(context))),
      child: ExpansionTile(
        initiallyExpanded: true,
        leading: Container(padding: const EdgeInsets.all(9), decoration: BoxDecoration(gradient: AdminColors.headerGradient, borderRadius: BorderRadius.circular(12)), child: Icon(icon, color: AdminColors.gold, size: 20)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5)),
        childrenPadding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        children: children,
      ),
    );
  }
}
