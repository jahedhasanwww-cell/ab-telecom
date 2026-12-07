import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/api_service.dart';
import '../core/app_state.dart';
import '../widgets/brand_badges.dart';
import '../widgets/request_animation_dialog.dart';

class AddBalanceScreen extends StatefulWidget {
  final ApiService api;
  final AppState state;
  final VoidCallback onSuccessRefresh;
  const AddBalanceScreen({super.key, required this.api, required this.state, required this.onSuccessRefresh});

  @override
  State<AddBalanceScreen> createState() => _AddBalanceScreenState();
}

class _AddBalanceScreenState extends State<AddBalanceScreen> {
  String _gateway = 'bKash';
  final _senderCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _trxCtrl = TextEditingController();
  bool _loading = false;

  Future<void> _submit() async {
    final amt = double.tryParse(_amountCtrl.text.trim()) ?? 0;
    if (!isValidElevenDigitPhone(_senderCtrl.text)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.state.t('সঠিক ১১ ডিজিটের সেন্ডার নম্বর দিন', 'Enter exact 11-digit sender number')), backgroundColor: Colors.red));
      return;
    }
    if (amt < 10 || _trxCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.state.t('সঠিক পরিমাণ ও TrxID পূরণ করুন', 'Fill amount and TrxID properly')), backgroundColor: Colors.red));
      return;
    }
    if (_loading) return;
    setState(() => _loading = true);
    final res = await executeAnimatedRequest(
      context: context,
      api: widget.api,
      state: widget.state,
      title: widget.state.t('ব্যালেন্স অ্যাড রিকোয়েস্ট', 'Add Balance Request'),
      subtitle: '$_gateway • ${_senderCtrl.text.trim()} • ৳${amt.toStringAsFixed(0)} (TrxID: ${_trxCtrl.text.trim()})',
      accentColor: _gateway == 'bKash' ? AppColors.bkashPink : AppColors.nagadOrange,
      action: () => widget.api.submitAddBalance(gateway: _gateway, senderNumber: _senderCtrl.text.trim(), amountMinor: (amt * 100).round(), trxId: _trxCtrl.text.trim()),
    );
    if (mounted) {
      setState(() => _loading = false);
      if (res != null) {
        widget.onSuccessRefresh();
        Navigator.pop(context);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final gw = widget.state.gateways;
    final adminNum = gw[_gateway]?.toString() ?? '01700000000 (Personal)';
    return Scaffold(
      appBar: AppBar(title: Text(widget.state.t('ব্যালেন্স যোগ করুন', 'Add Balance')), backgroundColor: AppColors.primaryBlue, foregroundColor: Colors.white),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Row(
            children: ['bKash', 'Nagad'].map((g) {
              final sel = _gateway == g;
              final col = g == 'bKash' ? AppColors.bkashPink : AppColors.nagadOrange;
              return Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: ChoiceChip(selected: sel, selectedColor: col, label: SizedBox(width: double.infinity, child: Text(g, textAlign: TextAlign.center, style: TextStyle(color: sel ? Colors.white : col, fontWeight: FontWeight.w800))), onSelected: (_) => setState(() => _gateway = g))));
            }).toList(),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(gradient: const LinearGradient(colors: [AppColors.deepNavy, AppColors.primaryBlue]), borderRadius: BorderRadius.circular(16)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$_gateway ${widget.state.t("পেমেন্ট নম্বর", "Payment Number")}', style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
                const SizedBox(height: 6),
                Row(children: [Expanded(child: Text(adminNum, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800))), IconButton(icon: const Icon(Icons.copy_rounded, color: Colors.white), onPressed: () { Clipboard.setData(ClipboardData(text: adminNum.split(' ').first)); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.state.t('নম্বর কপি হয়েছে', 'Number copied')))); })]),
                Text(gw['note']?.toString() ?? 'টাকা পাঠিয়ে TrxID সাবমিট করুন।', style: const TextStyle(color: Colors.white70, fontSize: 12)),
              ],
            ),
          ),
          const SizedBox(height: 18),
          TextField(controller: _senderCtrl, keyboardType: TextInputType.phone, inputFormatters: phoneInputFormatters(), decoration: InputDecoration(labelText: widget.state.t('যে নম্বর থেকে পাঠিয়েছেন (১১ ডিজিট)', 'Sender 11-Digit Number'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))),
          const SizedBox(height: 12),
          TextField(controller: _amountCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: widget.state.t('পরিমাণ (৳)', 'Amount (৳)'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))),
          const SizedBox(height: 12),
          TextField(controller: _trxCtrl, decoration: InputDecoration(labelText: 'TrxID', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))),
          const SizedBox(height: 20),
          SizedBox(height: 50, child: ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: AppColors.emerald, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))), onPressed: _loading ? null : _submit, child: _loading ? const CircularProgressIndicator(color: Colors.white) : Text(widget.state.t('রিকোয়েস্ট সাবমিট করুন', 'Submit Add Balance'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5)))),
        ],
      ),
    );
  }
}

class TransferScreen extends StatefulWidget {
  final ApiService api;
  final AppState state;
  final VoidCallback onSuccessRefresh;
  const TransferScreen({super.key, required this.api, required this.state, required this.onSuccessRefresh});

  @override
  State<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends State<TransferScreen> {
  final _phoneCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  bool _loading = false;

  Future<void> _submit() async {
    if (!isValidElevenDigitPhone(_phoneCtrl.text)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.state.t('সঠিক ১১ ডিজিটের প্রাপক নম্বর দিন', 'Enter exact 11-digit recipient number')), backgroundColor: Colors.red));
      return;
    }
    if (_loading) return;
    final amt = double.tryParse(_amountCtrl.text.trim()) ?? 0;
    setState(() => _loading = true);
    final res = await executeAnimatedRequest(
      context: context,
      api: widget.api,
      state: widget.state,
      title: widget.state.t('ব্যালেন্স ট্রান্সফার', 'Balance Transfer'),
      subtitle: '${_phoneCtrl.text.trim()} • ৳${amt.toStringAsFixed(0)}',
      accentColor: AppColors.primaryBlue,
      action: () => widget.api.transferBalance(recipientPhone: _phoneCtrl.text.trim(), amountMinor: (amt * 100).round(), pin: _pinCtrl.text.trim()),
    );
    if (mounted) {
      setState(() => _loading = false);
      if (res != null) {
        widget.onSuccessRefresh();
        Navigator.pop(context);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.state.t('ব্যালেন্স ট্রান্সফার', 'Balance Transfer')), backgroundColor: AppColors.primaryBlue, foregroundColor: Colors.white),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          TextField(controller: _phoneCtrl, keyboardType: TextInputType.phone, inputFormatters: phoneInputFormatters(), decoration: InputDecoration(labelText: widget.state.t('প্রাপকের ১১ ডিজিটের মোবাইল নম্বর', 'Recipient 11-Digit Number'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))),
          const SizedBox(height: 12),
          TextField(controller: _amountCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: widget.state.t('পরিমাণ (৳)', 'Amount (৳)'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))),
          const SizedBox(height: 12),
          TextField(controller: _pinCtrl, obscureText: true, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: widget.state.t('আপনার PIN', 'Your PIN'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))),
          const SizedBox(height: 20),
          SizedBox(height: 50, child: ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: AppColors.primaryBlue, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))), icon: const Icon(Icons.send_rounded), label: _loading ? const CircularProgressIndicator(color: Colors.white) : Text(widget.state.t('ট্রান্সফার করুন', 'Transfer Now'), style: const TextStyle(fontWeight: FontWeight.w700)), onPressed: _loading ? null : _submit)),
        ],
      ),
    );
  }
}

class WithdrawalScreen extends StatefulWidget {
  final ApiService api;
  final AppState state;
  final VoidCallback onSuccessRefresh;
  const WithdrawalScreen({super.key, required this.api, required this.state, required this.onSuccessRefresh});

  @override
  State<WithdrawalScreen> createState() => _WithdrawalScreenState();
}

class _WithdrawalScreenState extends State<WithdrawalScreen> {
  final _coinsCtrl = TextEditingController();
  final _accCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  String _method = 'Main Balance';
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _accCtrl.text = widget.state.user['phone']?.toString() ?? '';
  }

  Future<void> _submit() async {
    if (!isValidElevenDigitPhone(_accCtrl.text)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.state.t('সঠিক ১১ ডিজিটের অ্যাকাউন্ট নম্বর দিন', 'Enter exact 11-digit account number')), backgroundColor: Colors.red));
      return;
    }
    if (_loading) return;
    setState(() => _loading = true);
    final res = await executeAnimatedRequest(
      context: context,
      api: widget.api,
      state: widget.state,
      title: widget.state.t('কয়েন উইথড্র রিকোয়েস্ট', 'Coin Withdrawal'),
      subtitle: '$_method • ${_accCtrl.text.trim()} • ${_coinsCtrl.text.trim()} Coins',
      accentColor: Colors.amber.shade700,
      action: () => widget.api.withdrawCommission(coins: int.tryParse(_coinsCtrl.text.trim()) ?? 0, method: _method, accountNumber: _accCtrl.text.trim(), pin: _pinCtrl.text.trim()),
    );
    if (mounted) {
      setState(() => _loading = false);
      if (res != null) {
        widget.onSuccessRefresh();
        Navigator.pop(context);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final coins = toIntSafe(widget.state.user['coinBalance']);
    final rate = toDoubleSafe(widget.state.coinSettings['coinRateBdt'], 1.0);
    final minCoins = toIntSafe(widget.state.coinSettings['minWithdrawCoins'], 50);
    final bdtVal = (coins * rate).toStringAsFixed(2);
    return Scaffold(
      appBar: AppBar(title: Text(widget.state.t('কয়েন উইথড্র', 'Commission Withdrawal')), backgroundColor: AppColors.primaryBlue, foregroundColor: Colors.white),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Colors.amber.withAlpha(38), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.amber.withAlpha(120))),
            child: Row(children: [const Icon(Icons.monetization_on_rounded, color: Colors.amber, size: 36), const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(widget.state.t('আপনার মোট কয়েন', 'Available Coins'), style: const TextStyle(fontSize: 12.5)), Text('$coins Coins (= ৳$bdtVal)', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)), Text('Rate: 1 Coin = ৳${rate.toStringAsFixed(2)} • Min: $minCoins Coins', style: const TextStyle(fontSize: 11.5))]))]),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(value: _method, decoration: InputDecoration(labelText: widget.state.t('উইথড্র মাধ্যম', 'Method'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))), items: ['Main Balance', 'bKash', 'Nagad'].map((m) => DropdownMenuItem(value: m, child: Text(m))).toList(), onChanged: (v) => setState(() => _method = v ?? 'Main Balance')),
          const SizedBox(height: 12),
          TextField(controller: _coinsCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: '${widget.state.t("কয়েন পরিমাণ", "Coins")} (min $minCoins)', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))),
          const SizedBox(height: 12),
          TextField(controller: _accCtrl, keyboardType: TextInputType.phone, inputFormatters: phoneInputFormatters(), decoration: InputDecoration(labelText: widget.state.t('১১ ডিজিটের অ্যাকাউন্ট নম্বর', '11-Digit Account Number'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))),
          const SizedBox(height: 12),
          TextField(controller: _pinCtrl, obscureText: true, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: widget.state.t('PIN কোড', 'PIN Code'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))),
          const SizedBox(height: 18),
          SizedBox(height: 50, child: ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: AppColors.emerald, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))), onPressed: _loading ? null : _submit, child: _loading ? const CircularProgressIndicator(color: Colors.white) : Text(widget.state.t('উইথড্র রিকোয়েস্ট পাঠান', 'Submit Withdrawal'), style: const TextStyle(fontWeight: FontWeight.w700)))),
        ],
      ),
    );
  }
}

class MembershipScreen extends StatefulWidget {
  final ApiService api;
  final AppState state;
  final VoidCallback onSuccessRefresh;
  const MembershipScreen({super.key, required this.api, required this.state, required this.onSuccessRefresh});

  @override
  State<MembershipScreen> createState() => _MembershipScreenState();
}

class _MembershipScreenState extends State<MembershipScreen> {
  void _upgrade(String code, String title) {
    final pinCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${widget.state.t("আপগ্রেড করুন", "Upgrade to")} $title'),
        content: TextField(controller: pinCtrl, obscureText: true, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: widget.state.t('আপনার PIN দিন', 'Enter PIN'), border: const OutlineInputBorder())),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(widget.state.t('বাতিল', 'Cancel'))),
          ElevatedButton(
            onPressed: () async {
              final pin = pinCtrl.text.trim();
              if (pin.length < 4) return;
              if (ctx.mounted) Navigator.pop(ctx);
              final res = await executeAnimatedRequest(
                context: context,
                api: widget.api,
                state: widget.state,
                title: widget.state.t('মেম্বারশিপ আপগ্রেড', 'Membership Upgrade'),
                subtitle: '$title Membership',
                accentColor: const Color(0xFF6D28D9),
                action: () => widget.api.upgradeMembership(code, pin),
              );
              if (res != null) {
                widget.onSuccessRefresh();
                if (mounted) setState(() {});
              }
            },
            child: Text(widget.state.t('নিশ্চিত করুন', 'Confirm')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final current = (widget.state.user['membershipLevel']?.toString() ?? 'PREMIUM').toUpperCase();
    final plans = widget.state.memberships.isNotEmpty
        ? widget.state.memberships
        : [
            {'code': 'PREMIUM', 'title': 'Premium', 'price_minor': 0, 'recharge_commission_pct': 2.5, 'mbanking_commission_pct': 0, 'offer_commission_pct': 0, 'offer_extra_discount_minor': 0, 'shop_commission_pct': 0},
            {'code': 'PRO', 'title': 'Pro', 'price_minor': 50000, 'recharge_commission_pct': 3.5, 'mbanking_commission_pct': 0.5, 'offer_commission_pct': 1.0, 'offer_extra_discount_minor': 500, 'shop_commission_pct': 2.0},
          ];

    return Scaffold(
      appBar: AppBar(title: Text(widget.state.t('মেম্বারশিপ প্ল্যান', 'Membership')), backgroundColor: AppColors.deepNavy, foregroundColor: Colors.white),
      body: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: plans.length,
        itemBuilder: (_, i) {
          final p = Map<String, dynamic>.from(plans[i]);
          final code = p['code']?.toString().toUpperCase() ?? 'PREMIUM';
          final isPro = code == 'PRO';
          final isCurrent = current == code;
          final priceMinor = toIntSafe(p['price_minor']);
          final flatOfferMinor = toIntSafe(p['offer_extra_discount_minor']);
          return Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(gradient: LinearGradient(colors: isPro ? [const Color(0xFF1A1046), const Color(0xFF4A25AA)] : [const Color(0xFF0E49B5), const Color(0xFF0EA66C)]), borderRadius: BorderRadius.circular(22), boxShadow: [BoxShadow(color: Colors.black.withAlpha(45), blurRadius: 14, offset: const Offset(0, 6))]),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: Colors.white.withAlpha(35), shape: BoxShape.circle), child: Icon(isPro ? Icons.diamond_rounded : Icons.workspace_premium_rounded, color: Colors.amberAccent, size: 32)),
                    const SizedBox(width: 14),
                    Expanded(child: Text(p['title']?.toString() ?? code, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900))),
                    Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), decoration: BoxDecoration(color: Colors.white.withAlpha(40), borderRadius: BorderRadius.circular(20)), child: Text(priceMinor == 0 ? 'Free' : widget.state.formatBdt(priceMinor), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800))),
                  ],
                ),
                const SizedBox(height: 14),
                _commLine(widget.state.t('মোবাইল রিচার্জ কমিশন', 'Mobile Recharge Commission'), '${toDoubleSafe(p['recharge_commission_pct'])}%'),
                _commLine(widget.state.t('বিকাশ / নগদ কমিশন', 'bKash / Nagad Commission'), '${toDoubleSafe(p['mbanking_commission_pct'])}%'),
                _commLine(widget.state.t('অফার কমিশন (%)', 'Offer Commission (%)'), '${toDoubleSafe(p['offer_commission_pct'])}%'),
                if (flatOfferMinor > 0) _commLine(widget.state.t('প্রতি অফারে অতিরিক্ত ফ্ল্যাট ছাড়', 'Extra Flat Offer Discount'), widget.state.formatBdt(flatOfferMinor)),
                _commLine(widget.state.t('মাই শপ কমিশন', 'My Shop Commission'), '${toDoubleSafe(p['shop_commission_pct'])}%'),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: isCurrent ? Colors.white24 : Colors.amberAccent, foregroundColor: isCurrent ? Colors.white : Colors.black87, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                    onPressed: isCurrent ? null : () => _upgrade(code, p['title']?.toString() ?? code),
                    child: Text(isCurrent ? widget.state.t('বর্তমান মেম্বারশিপ', 'Current Active Plan') : widget.state.t('আপগ্রেড করুন', 'Upgrade Now'), style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _commLine(String k, String v) => Padding(padding: const EdgeInsets.only(bottom: 6), child: Row(children: [const Icon(Icons.check_circle_rounded, color: Colors.amberAccent, size: 17), const SizedBox(width: 8), Expanded(child: Text('$k: $v', style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w700)))]));
}

class HistoryScreen extends StatefulWidget {
  final ApiService api;
  final AppState state;
  final bool shopOnly;
  const HistoryScreen({super.key, required this.api, required this.state, this.shopOnly = false});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<dynamic> _items = [];
  bool _loading = true;
  String _filter = 'ALL';
  String _search = '';
  DateTimeRange? _dateRange;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _fmtDate(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _pickDates() async {
    final res = await showDateRangePicker(context: context, firstDate: DateTime(2024), lastDate: DateTime.now().add(const Duration(days: 1)), initialDateRange: _dateRange);
    if (res != null) { setState(() => _dateRange = res); _load(); }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final from = _dateRange != null ? _fmtDate(_dateRange!.start) : null;
      final to = _dateRange != null ? _fmtDate(_dateRange!.end) : null;
      _items = widget.shopOnly ? await widget.api.getShopHistory(from: from, to: to) : await widget.api.getFullHistory(type: _filter, from: from, to: to);
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final q = _search.trim().toLowerCase();
    final filtered = q.isEmpty
        ? _items
        : _items.where((raw) {
            final m = Map<String, dynamic>.from(raw);
            final ordNo = '#ab-${toIntSafe(m['order_no'])}';
            return (m['target_phone']?.toString().toLowerCase().contains(q) ?? false) ||
                (m['provider']?.toString().toLowerCase().contains(q) ?? false) ||
                (m['trnx_note']?.toString().toLowerCase().contains(q) ?? false) ||
                (m['order_type']?.toString().toLowerCase().contains(q) ?? false) ||
                ordNo.contains(q);
          }).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.shopOnly ? widget.state.t('মাই শপ হিস্টরি', 'My Shop History') : widget.state.t('লেনদেন হিস্টরি', 'Transaction History')),
        flexibleSpace: Container(decoration: const BoxDecoration(gradient: AppColors.headerGradient)),
        foregroundColor: Colors.white,
        actions: [IconButton(tooltip: 'তারিখ ফিল্টার', icon: const Icon(Icons.date_range_rounded), onPressed: _pickDates)],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
            child: TextField(
              onChanged: (v) => setState(() => _search = v),
              decoration: InputDecoration(
                hintText: widget.state.t('নম্বর, অর্ডার আইডি (#AB-1001) বা TrxID খুঁজুন...', 'Search phone, #AB-ID, or TrxID...'),
                prefixIcon: const Icon(Icons.search_rounded),
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
          if (_dateRange != null)
            Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6), color: AppColors.primaryBlue.withAlpha(24), child: Row(children: [const Icon(Icons.calendar_today, size: 15, color: AppColors.primaryBlue), const SizedBox(width: 8), Expanded(child: Text('${_fmtDate(_dateRange!.start)}  →  ${_fmtDate(_dateRange!.end)}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))), TextButton(onPressed: () { setState(() => _dateRange = null); _load(); }, child: const Text('Clear'))])),
          if (!widget.shopOnly)
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                children: ['ALL', 'RECHARGE', 'MBANKING', 'OFFER', 'ADD_BALANCE', 'SHOP', 'MEMBERSHIP'].map((f) => Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(selected: _filter == f, label: Text(f), onSelected: (_) { setState(() => _filter = f); _load(); }))).toList(),
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                    ? Center(child: Text(widget.state.t('কোনো লেনদেন পাওয়া যায়নি', 'No transactions found')))
                    : RefreshIndicator(onRefresh: _load, child: ListView.builder(padding: const EdgeInsets.all(14), itemCount: filtered.length, itemBuilder: (_, i) => HistoryTileCard(item: Map<String, dynamic>.from(filtered[i]), state: widget.state))),
          ),
        ],
      ),
    );
  }
}

void showFullScreenReceiptImage(BuildContext context, String imageSource) {
  showDialog(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: Colors.black,
      insetPadding: const EdgeInsets.all(10),
      child: Stack(
        children: [
          InteractiveViewer(minScale: 0.8, maxScale: 4.5, child: Center(child: buildDynamicImage(imageSource, fit: BoxFit.contain))),
          Positioned(top: 8, right: 8, child: IconButton.filled(style: IconButton.styleFrom(backgroundColor: Colors.redAccent), icon: const Icon(Icons.close, color: Colors.white), onPressed: () => Navigator.pop(ctx))),
        ],
      ),
    ),
  );
}

void showTransactionReceiptModal(BuildContext context, Map<String, dynamic> item, AppState state) {
  final status = (item['status']?.toString() ?? 'PENDING').toUpperCase();
  final Color statusColor = status == 'COMPLETE' ? AppColors.emerald : status == 'CANCEL' ? Colors.redAccent : status == 'PROCESSING' ? Colors.blueAccent : Colors.orange;
  final orderNo = toIntSafe(item['order_no']);
  final type = item['order_type']?.toString() ?? '';
  final provider = item['provider']?.toString() ?? type;
  final phone = item['target_phone']?.toString() ?? '';
  final amount = state.formatBdt(item['amount_minor']);
  final discMinor = toIntSafe(item['discount_minor']);
  final memberDiscMinor = toIntSafe(item['member_discount_minor']);
  final cost = state.formatBdt(item['cost_minor'] ?? item['amount_minor']);
  final note = item['trnx_note']?.toString() ?? '';
  final receiptImg = item['receipt_image']?.toString().trim() ?? '';
  final time = formatDhakaTime(item['created_at']);
  final coin = toIntSafe(item['coin_reward']);

  final fullReceipt = '${state.appName} Receipt\n${orderNo > 0 ? "Order: #AB-$orderNo\n" : ""}Service: $provider ($type)\nNumber: $phone\nRegular Amount: $amount\n${discMinor > 0 ? "Discount: -${state.formatBdt(discMinor)}\n" : ""}${memberDiscMinor > 0 ? "Member Discount: -${state.formatBdt(memberDiscMinor)}\n" : ""}Total Cost: $cost\nStatus: $status\nTrnx/Note: $note\nTime: $time';

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 42, height: 4, decoration: BoxDecoration(color: Colors.grey.withAlpha(110), borderRadius: BorderRadius.circular(4))),
            const SizedBox(height: 14),
            Row(
              children: [
                ProviderLogoBadge(provider: provider, orderType: type, size: 50),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${orderNo > 0 ? "#AB-$orderNo • " : ""}$provider', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)), Text('$type • $time', style: TextStyle(fontSize: 11.5, color: Colors.grey.shade500))])),
                Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: statusColor, borderRadius: BorderRadius.circular(10)), child: Text(status, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11.5))),
              ],
            ),
            const Divider(height: 22),
            _copyableReceiptRow(ctx, state.t('নম্বর (ট্যাপ করে কপি)', 'Number (Tap to Copy)'), phone, copyVal: phone),
            _copyableReceiptRow(ctx, state.t('রেগুলার পরিমাণ', 'Regular Amount'), amount, copyVal: (toDoubleSafe(item['amount_minor']) / 100).toStringAsFixed(0)),
            if (discMinor > 0) _copyableReceiptRow(ctx, state.t('অফার/শপ ডিসকাউন্ট', 'Offer/Shop Discount'), '-${state.formatBdt(discMinor)}'),
            if (memberDiscMinor > 0) _copyableReceiptRow(ctx, state.t('মেম্বারশিপ ডিসকাউন্ট', 'Member Discount'), '-${state.formatBdt(memberDiscMinor)}'),
            _copyableReceiptRow(ctx, state.t('মোট খরচ', 'Final Cost'), cost),
            if (coin > 0) _copyableReceiptRow(ctx, state.t('কয়েন বোনাস', 'Coin Reward'), '+$coin Coins'),
            if (note.isNotEmpty) _copyableReceiptRow(ctx, 'Trnx / Last No / Note', note, copyVal: note),
            if (receiptImg.isNotEmpty) ...[
              const SizedBox(height: 12),
              Align(alignment: Alignment.centerLeft, child: Text(state.t('অ্যাডমিনের পাঠানো রিসিট ছবি (জুম করতে ট্যাপ করুন)', 'Attached Receipt Photo (Tap to Zoom)'), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.emerald))),
              const SizedBox(height: 8),
              GestureDetector(onTap: () => showFullScreenReceiptImage(ctx, receiptImg), child: ClipRRect(borderRadius: BorderRadius.circular(14), child: SizedBox(height: 190, width: double.infinity, child: buildDynamicImage(receiptImg, fit: BoxFit.cover)))),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.primaryBlue, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                icon: const Icon(Icons.copy_all_rounded),
                label: Text(state.t('সম্পূর্ণ রিসিট কপি / শেয়ার করুন', 'Copy Full Receipt'), style: const TextStyle(fontWeight: FontWeight.w800)),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: fullReceipt));
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(state.t('রিসিট কপি করা হয়েছে!', 'Full receipt copied!')), backgroundColor: AppColors.emerald));
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Widget _copyableReceiptRow(BuildContext ctx, String label, String value, {String? copyVal}) {
  return InkWell(
    onTap: copyVal != null && copyVal.isNotEmpty ? () { Clipboard.setData(ClipboardData(text: copyVal)); ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('কপি হয়েছে: $copyVal'), duration: const Duration(seconds: 1))); } : null,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(label, style: TextStyle(fontSize: 13, color: Colors.grey.shade500, fontWeight: FontWeight.w600)),
        const SizedBox(width: 10),
        Flexible(child: Row(mainAxisSize: MainAxisSize.min, children: [Flexible(child: Text(value, textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5))), if (copyVal != null && copyVal.isNotEmpty) ...[const SizedBox(width: 6), const Icon(Icons.copy_rounded, size: 15, color: AppColors.primaryBlue)]])),
      ]),
    ),
  );
}

class HistoryTileCard extends StatelessWidget {
  final Map<String, dynamic> item;
  final AppState state;
  const HistoryTileCard({super.key, required this.item, required this.state});

  @override
  Widget build(BuildContext context) {
    final status = (item['status']?.toString() ?? 'PENDING').toUpperCase();
    final Color statusColor = status == 'COMPLETE' ? AppColors.emerald : status == 'CANCEL' ? Colors.redAccent : status == 'PROCESSING' ? Colors.blueAccent : Colors.orange;
    final statusLabel = status == 'COMPLETE' ? 'Complete' : status == 'CANCEL' ? 'Cancel' : status == 'PROCESSING' ? 'Processing' : 'Pending';
    final type = item['order_type']?.toString() ?? '';
    final provider = item['provider']?.toString() ?? type;
    final phone = item['target_phone']?.toString() ?? '';
    final note = item['trnx_note']?.toString() ?? '';
    final hasReceipt = (item['receipt_image']?.toString().trim() ?? '').isNotEmpty;
    final orderNo = toIntSafe(item['order_no']);
    final isIn = type == 'ADD_BALANCE' || type == 'ADMIN_RECEIVE' || type == 'TRANSFER_IN';

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => showTransactionReceiptModal(context, item, state),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(color: AppColors.cardBg(context), borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.cardBorder(context), width: 1.2), boxShadow: [BoxShadow(color: Colors.black.withAlpha(12), blurRadius: 8, offset: const Offset(0, 3))]),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ProviderLogoBadge(provider: provider, orderType: type, size: 46),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Expanded(child: Text('${orderNo > 0 ? "#AB-$orderNo • " : ""}${phone.isNotEmpty ? phone : provider}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14))), Text(isIn ? '+${state.formatBdt(item['amount_minor'])}' : state.formatBdt(item['cost_minor'] ?? item['amount_minor']), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5, color: isIn ? AppColors.emerald : null))]),
                  const SizedBox(height: 5),
                  Row(children: [
                    Text('$provider • $type', style: TextStyle(fontSize: 12, color: Colors.grey.shade500, fontWeight: FontWeight.w600)),
                    const SizedBox(width: 8),
                    Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), decoration: BoxDecoration(color: statusColor, borderRadius: BorderRadius.circular(6)), child: Text(statusLabel, style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700))),
                    if (hasReceipt) ...[const SizedBox(width: 6), const Icon(Icons.photo_library_rounded, size: 15, color: AppColors.emerald)],
                  ]),
                  if (note.isNotEmpty) ...[const SizedBox(height: 5), Text('Trnx: $note', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: status == 'CANCEL' ? Colors.redAccent : Colors.grey.shade500))],
                  const SizedBox(height: 3),
                  Text(formatDhakaTime(item['created_at']), style: TextStyle(fontSize: 10.5, color: Colors.grey.shade500)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ChangePinScreen extends StatefulWidget {
  final ApiService api;
  final AppState state;
  const ChangePinScreen({super.key, required this.api, required this.state});

  @override
  State<ChangePinScreen> createState() => _ChangePinScreenState();
}

class _ChangePinScreenState extends State<ChangePinScreen> {
  final _oldCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  bool _loading = false;

  Future<void> _save() async {
    setState(() => _loading = true);
    try {
      final msg = await widget.api.changePin(_oldCtrl.text.trim(), _newCtrl.text.trim());
      if (mounted) { ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: AppColors.emerald)); Navigator.pop(context); }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.api.extractError(e)), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.state.t('PIN পরিবর্তন করুন', 'Change Pin')), backgroundColor: AppColors.primaryBlue, foregroundColor: Colors.white),
      body: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(controller: _oldCtrl, obscureText: true, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: widget.state.t('বর্তমান PIN', 'Current PIN'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))),
            const SizedBox(height: 12),
            TextField(controller: _newCtrl, obscureText: true, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: widget.state.t('নতুন PIN (৪-৬ ডিজিট)', 'New PIN (4-6 digits)'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))),
            const SizedBox(height: 18),
            SizedBox(height: 48, child: ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: AppColors.primaryBlue, foregroundColor: Colors.white), onPressed: _loading ? null : _save, child: _loading ? const CircularProgressIndicator(color: Colors.white) : Text(widget.state.t('সেভ করুন', 'Update PIN')))),
          ],
        ),
      ),
    );
  }
}

class DevicesScreen extends StatefulWidget {
  final ApiService api;
  final AppState state;
  const DevicesScreen({super.key, required this.api, required this.state});

  @override
  State<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends State<DevicesScreen> {
  List<dynamic> _devices = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try { _devices = await widget.api.getDevices(); } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.state.t('আমার ডিভাইস', 'My Device')), backgroundColor: AppColors.primaryBlue, foregroundColor: Colors.white),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              padding: const EdgeInsets.all(14),
              itemCount: _devices.length,
              itemBuilder: (_, i) {
                final d = _devices[i];
                return Card(child: ListTile(leading: const Icon(Icons.smartphone_rounded, color: AppColors.primaryBlue), title: Text(d['device_name']?.toString() ?? 'Device'), subtitle: Text('ID: ${d['device_id']}\nIP: ${d['last_ip']}')));
              },
            ),
    );
  }
}

class NotificationsScreen extends StatefulWidget {
  final ApiService api;
  final AppState state;
  const NotificationsScreen({super.key, required this.api, required this.state});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<dynamic> _alerts = [];
  List<dynamic> _notices = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await widget.api.getMyNotifications();
      _alerts = List<dynamic>.from(res['alerts'] ?? []);
      _notices = List<dynamic>.from(res['notices'] ?? []);
    } catch (_) {
      _notices = widget.state.notices;
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(title: Text(widget.state.t('নোটিফিকেশন ও নোটিশ', 'Notifications')), backgroundColor: AppColors.primaryBlue, foregroundColor: Colors.white, bottom: TabBar(labelColor: Colors.white, unselectedLabelColor: Colors.white70, tabs: [Tab(text: widget.state.t('আমার অ্যালার্ট', 'My Alerts')), Tab(text: widget.state.t('অফিশিয়াল নোটিশ', 'Notices'))])),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  _alerts.isEmpty
                      ? Center(child: Text(widget.state.t('কোনো ব্যক্তিগত অ্যালার্ট নেই', 'No order alerts yet')))
                      : ListView.builder(
                          padding: const EdgeInsets.all(14),
                          itemCount: _alerts.length,
                          itemBuilder: (_, i) {
                            final a = _alerts[i];
                            return Card(margin: const EdgeInsets.only(bottom: 10), child: ListTile(leading: const CircleAvatar(backgroundColor: AppColors.emerald, child: Icon(Icons.notifications_active, color: Colors.white)), title: Text(a['title']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w800)), subtitle: Text('${a['body'] ?? ''}\n${formatDhakaTime(a['created_at'])}')));
                          },
                        ),
                  _notices.isEmpty
                      ? Center(child: Text(widget.state.t('কোনো নোটিশ নেই', 'No notices yet')))
                      : ListView.builder(
                          padding: const EdgeInsets.all(14),
                          itemCount: _notices.length,
                          itemBuilder: (_, i) {
                            final n = _notices[i];
                            return Card(margin: const EdgeInsets.only(bottom: 12), child: ListTile(leading: const CircleAvatar(backgroundColor: AppColors.primaryBlue, child: Icon(Icons.campaign_rounded, color: Colors.white)), title: Text(n['title']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Padding(padding: const EdgeInsets.only(top: 6), child: Text(n['body']?.toString() ?? ''))));
                          },
                        ),
                ],
              ),
      ),
    );
  }
}
