import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/api_service.dart';
import '../core/app_state.dart';
import '../widgets/request_animation_dialog.dart';

class RechargeFlowScreen extends StatefulWidget {
  final ApiService api;
  final AppState state;
  final VoidCallback onSuccessRefresh;
  const RechargeFlowScreen({super.key, required this.api, required this.state, required this.onSuccessRefresh});

  @override
  State<RechargeFlowScreen> createState() => _RechargeFlowScreenState();
}

class _RechargeFlowScreenState extends State<RechargeFlowScreen> {
  final _phoneCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  String _operator = 'Robi';
  int _step = 0;
  bool _loading = false;
  Map<String, dynamic>? _receipt;

  final List<Map<String, dynamic>> _ops = [
    {'name': 'GP', 'color': const Color(0xFF0078D7), 'prefix': ['017', '013']},
    {'name': 'Robi', 'color': const Color(0xFFE31837), 'prefix': ['018']},
    {'name': 'Airtel', 'color': const Color(0xFFD9001B), 'prefix': ['016']},
    {'name': 'Banglalink', 'color': const Color(0xFFF47920), 'prefix': ['019', '014']},
    {'name': 'Teletalk', 'color': const Color(0xFF1B9E4B), 'prefix': ['015']},
  ];

  void _autoDetectOperator(String val) {
    if (val.length >= 3) {
      final pre = val.substring(0, 3);
      for (final o in _ops) {
        if ((o['prefix'] as List).contains(pre)) {
          if (_operator != o['name']) setState(() => _operator = o['name'] as String);
          break;
        }
      }
    }
  }

  double get _amount => double.tryParse(_amountCtrl.text.trim()) ?? 0;
  double get _commPct => toDoubleSafe(widget.state.user['rechargeCommissionPct'], 2.5);
  double get _commission => (_amount * _commPct) / 100.0;
  double get _cost => (_amount - _commission).clamp(0, double.infinity);

  Future<void> _confirmSubmit() async {
    if (_loading) return;
    if (_pinCtrl.text.trim().length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.state.t('সঠিক PIN কোড দিন', 'Enter valid PIN'))));
      return;
    }
    setState(() => _loading = true);
    final order = await executeAnimatedRequest(
      context: context,
      api: widget.api,
      state: widget.state,
      title: widget.state.t('মোবাইল রিচার্জ রিকোয়েস্ট', 'Mobile Recharge'),
      subtitle: '$_operator • ${_phoneCtrl.text.trim()} • ৳${_amount.toStringAsFixed(0)}',
      accentColor: AppColors.primaryBlue,
      action: () => widget.api.submitRecharge(
        operatorName: _operator,
        targetPhone: _phoneCtrl.text.trim(),
        amountMinor: (_amount * 100).round(),
        pin: _pinCtrl.text.trim(),
      ),
    );
    if (mounted) {
      setState(() {
        _loading = false;
        if (order != null) {
          widget.onSuccessRefresh();
          _receipt = order;
          _step = 2;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = _step == 0
        ? widget.state.t('মোবাইল রিচার্জ', 'Mobile Recharge')
        : _step == 1
            ? widget.state.t('নিশ্চিত করুন', 'Confirm')
            : widget.state.t('রিকোয়েস্ট সম্পন্ন', 'Complete Request');

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        backgroundColor: AppColors.primaryBlue,
        foregroundColor: Colors.white,
        leading: _step == 1 ? IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => setState(() => _step = 0)) : null,
      ),
      body: _step == 0
          ? _buildStep1()
          : _step == 1
              ? _buildStep2()
              : _buildStep3Receipt(
                  heading: widget.state.t('রিচার্জ রিকোয়েস্ট পাঠানো হয়েছে!', 'Recharge Request sent!'),
                  providerLabel: _operator,
                ),
    );
  }

  Widget _buildStep1() {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        Text(widget.state.t('অপারেটর সিলেক্ট করুন', 'Select Operator'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
        const SizedBox(height: 10),
        SizedBox(
          height: 46,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _ops.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final o = _ops[i];
              final sel = _operator == o['name'];
              final color = o['color'] as Color;
              return ChoiceChip(
                selected: sel,
                selectedColor: color,
                label: Text(o['name'] as String, style: TextStyle(color: sel ? Colors.white : color, fontWeight: FontWeight.w700)),
                onSelected: (_) => setState(() => _operator = o['name'] as String),
              );
            },
          ),
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppColors.cardBg(context),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.cardBorder(context)),
            boxShadow: [BoxShadow(color: Colors.black.withAlpha(14), blurRadius: 12, offset: const Offset(0, 4))],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                inputFormatters: phoneInputFormatters(),
                onChanged: _autoDetectOperator,
                decoration: InputDecoration(
                  labelText: widget.state.t('মোবাইল নম্বর', 'Mobile number'),
                  hintText: '018XXXXXXXX',
                  prefixIcon: const Icon(Icons.phone_android_rounded, color: AppColors.primaryBlue),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _amountCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: widget.state.t('পরিমাণ (৳)', 'Amount (৳)'),
                  prefixIcon: const Icon(Icons.payments_outlined, color: AppColors.emerald),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 14),
              Text(widget.state.t('কুইক অ্যামাউন্ট', 'Quick Amount'), style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [20, 50, 100, 150].map((amt) {
                  return ActionChip(
                    backgroundColor: AppColors.primaryBlue.withAlpha(22),
                    label: Text('৳$amt', style: const TextStyle(color: AppColors.primaryBlue, fontWeight: FontWeight.w700)),
                    onPressed: () => setState(() => _amountCtrl.text = '$amt'),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        SizedBox(
          height: 52,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primaryBlue, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
            icon: const Icon(Icons.arrow_forward_rounded),
            label: Text(widget.state.t('পরবর্তী ধাপ', 'Next'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            onPressed: () {
              if (!isValidElevenDigitPhone(_phoneCtrl.text) || _amount < 10) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.state.t('সঠিক ১১ ডিজিটের মোবাইল নম্বর ও কমপক্ষে ৳১০ দিন', 'Enter valid phone & min ৳10'))));
                return;
              }
              setState(() => _step = 1);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildStep2() {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppColors.cardBg(context),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.primaryBlue.withAlpha(60)),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Chip(label: Text(_operator, style: const TextStyle(fontWeight: FontWeight.w700))),
                  Text(_phoneCtrl.text.trim(), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  Text('৳${_amount.toStringAsFixed(0)}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.primaryBlue)),
                ],
              ),
              const Divider(height: 24),
              _infoRow('Commission (${_commPct.toStringAsFixed(1)}%)', '৳${_commission.toStringAsFixed(2)}', Colors.green),
              const SizedBox(height: 8),
              _infoRow('Coin', '0', Colors.orange),
              const SizedBox(height: 8),
              _infoRow('Cost', '৳${_cost.toStringAsFixed(2)}', Colors.redAccent, bold: true),
            ],
          ),
        ),
        const SizedBox(height: 22),
        TextField(
          controller: _pinCtrl,
          obscureText: true,
          keyboardType: TextInputType.number,
          maxLength: 6,
          decoration: InputDecoration(labelText: widget.state.t('PIN কোড দিন', 'Enter pin code'), prefixIcon: const Icon(Icons.key_rounded, color: AppColors.primaryBlue), border: OutlineInputBorder(borderRadius: BorderRadius.circular(14))),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 52,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.emerald, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
            icon: const Icon(Icons.send_rounded),
            label: _loading ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5)) : Text(widget.state.t('নিশ্চিত করুন', 'Confirm'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            onPressed: _loading ? null : _confirmSubmit,
          ),
        ),
      ],
    );
  }

  Widget _buildStep3Receipt({required String heading, required String providerLabel}) {
    final nowStr = (_receipt?['created_at']?.toString() ?? DateTime.now().toIso8601String()).replaceFirst('T', ' ').split('.').first;
    final receiptText = 'AB Telecom Receipt\nNumber: ${_phoneCtrl.text.trim()}\nProvider: $providerLabel\nAmount: ৳${_amount.toStringAsFixed(0)}\nCharge: ৳${_cost.toStringAsFixed(2)}\nTime: $nowStr';

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: IconButton.filledTonal(
            icon: const Icon(Icons.share_rounded, color: AppColors.primaryBlue),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: receiptText));
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.state.t('রিসিট কপি করা হয়েছে!', 'Receipt copied to clipboard!'))));
            },
          ),
        ),
        const Center(child: CircleAvatar(radius: 36, backgroundColor: AppColors.emerald, child: Icon(Icons.check_rounded, size: 46, color: Colors.white))),
        const SizedBox(height: 14),
        Center(child: Text(heading, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.primaryBlue))),
        const SizedBox(height: 18),
        Container(
          decoration: BoxDecoration(color: AppColors.cardBg(context), borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.cardBorder(context))),
          child: Column(
            children: [
              _receiptRow('Number', _phoneCtrl.text.trim(), shaded: true),
              _receiptRow('Amount', '৳${_amount.toStringAsFixed(0)}'),
              _receiptRow('Charge / Cost', '৳${_cost.toStringAsFixed(2)}', shaded: true),
              _receiptRow('Time', nowStr),
              _receiptRow('Operator', providerLabel, shaded: true),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const Center(child: Text('AB Telecom', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.primaryBlue, fontSize: 15))),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                icon: const Icon(Icons.arrow_back_rounded),
                label: Text(widget.state.t('হোমে ফিরুন', 'Back to home')),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.primaryBlue, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                icon: const Icon(Icons.add_rounded),
                label: Text(widget.state.t('নতুন রিকোয়েস্ট', 'New Request')),
                onPressed: () {
                  _phoneCtrl.clear();
                  _amountCtrl.clear();
                  _pinCtrl.clear();
                  setState(() => _step = 0);
                },
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _infoRow(String label, String val, Color c, {bool bold = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(fontSize: 14.5, fontWeight: bold ? FontWeight.w700 : FontWeight.w500)),
        Text(val, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c)),
      ],
    );
  }

  Widget _receiptRow(String k, String v, {bool shaded = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      color: shaded ? AppColors.primaryBlue.withAlpha(14) : Colors.transparent,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k, style: const TextStyle(fontWeight: FontWeight.w600)),
          Text(v, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class MbankingFlowScreen extends StatefulWidget {
  final ApiService api;
  final AppState state;
  final VoidCallback onSuccessRefresh;
  final bool embeddedInTab;

  const MbankingFlowScreen({super.key, required this.api, required this.state, required this.onSuccessRefresh, this.embeddedInTab = false});

  @override
  State<MbankingFlowScreen> createState() => _MbankingFlowScreenState();
}

class _MbankingFlowScreenState extends State<MbankingFlowScreen> {
  final _phoneCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  String _provider = 'bKash';
  String _mode = 'Send Money';
  int _step = 0;
  bool _loading = false;
  Map<String, dynamic>? _receipt;

  double get _amount => double.tryParse(_amountCtrl.text.trim()) ?? 0;
  Color get _brandColor => _provider == 'bKash' ? AppColors.bkashPink : AppColors.nagadOrange;

  Future<void> _submit() async {
    if (_loading) return;
    if (_pinCtrl.text.trim().length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.state.t('সঠিক PIN দিন', 'Enter valid PIN'))));
      return;
    }
    setState(() => _loading = true);
    final order = await executeAnimatedRequest(
      context: context,
      api: widget.api,
      state: widget.state,
      title: '$_provider • $_mode',
      subtitle: '${_phoneCtrl.text.trim()} • ৳${_amount.toStringAsFixed(0)}',
      accentColor: _brandColor,
      action: () => widget.api.submitMbanking(
        provider: _provider,
        targetPhone: _phoneCtrl.text.trim(),
        amountMinor: (_amount * 100).round(),
        transferMode: _mode,
        pin: _pinCtrl.text.trim(),
      ),
    );
    if (mounted) {
      setState(() {
        _loading = false;
        if (order != null) {
          widget.onSuccessRefresh();
          _receipt = order;
          _step = 2;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = _step == 0 ? _buildInput() : _step == 1 ? _buildConfirm() : _buildReceipt();
    if (widget.embeddedInTab) {
      return Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(18, 46, 18, 16),
            decoration: BoxDecoration(gradient: LinearGradient(colors: [_brandColor, AppColors.deepNavy])),
            child: Row(
              children: [
                if (_step == 1) IconButton(icon: const Icon(Icons.arrow_back, color: Colors.white), onPressed: () => setState(() => _step = 0)),
                const Icon(Icons.account_balance_wallet_rounded, color: Colors.white, size: 26),
                const SizedBox(width: 10),
                Text(widget.state.t('বিকাশ / নগদ ট্রান্সফার', 'bKash / Nagad Transfer'), style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
              ],
            ),
          ),
          Expanded(child: content),
        ],
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.state.t('বিকাশ / নগদ ট্রান্সফার', 'bKash / Nagad')),
        backgroundColor: _brandColor,
        foregroundColor: Colors.white,
        leading: _step == 1 ? IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => setState(() => _step = 0)) : null,
      ),
      body: content,
    );
  }

  Widget _buildInput() {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        Text(widget.state.t('মাধ্যম সিলেক্ট করুন (বিকাশ অথবা নগদ)', 'Select Provider (bKash or Nagad)'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
        const SizedBox(height: 10),
        Row(
          children: [
            _providerTile('bKash', 'বিকাশ', AppColors.bkashPink, Icons.flash_on_rounded),
            const SizedBox(width: 12),
            _providerTile('Nagad', 'নগদ', AppColors.nagadOrange, Icons.account_balance_wallet_rounded),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppColors.cardBg(context),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _brandColor.withAlpha(70)),
            boxShadow: [BoxShadow(color: Colors.black.withAlpha(12), blurRadius: 10, offset: const Offset(0, 4))],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                children: ['Send Money', 'Cash In', 'Personal'].map((m) {
                  return ChoiceChip(
                    selected: _mode == m,
                    selectedColor: _brandColor,
                    label: Text(m, style: TextStyle(color: _mode == m ? Colors.white : null, fontWeight: FontWeight.w600, fontSize: 12.5)),
                    onSelected: (_) => setState(() => _mode = m),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                inputFormatters: phoneInputFormatters(),
                decoration: InputDecoration(labelText: '$_provider ${widget.state.t("নম্বর", "Number")}', hintText: '01XXXXXXXXX', prefixIcon: Icon(Icons.phone_iphone_rounded, color: _brandColor), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _amountCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: widget.state.t('টাকার পরিমাণ (৳)', 'Amount (৳)'), prefixIcon: Icon(Icons.currency_exchange_rounded, color: _brandColor), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
              ),
              const SizedBox(height: 14),
              Text(widget.state.t('কুইক ব্যালেন্স', 'Quick Balance'), style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [1000, 2040, 3060, 5100, 10200].map((amt) {
                  return ActionChip(
                    backgroundColor: _brandColor.withAlpha(24),
                    label: Text('৳$amt', style: TextStyle(color: _brandColor, fontWeight: FontWeight.w800)),
                    onPressed: () => setState(() => _amountCtrl.text = '$amt'),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        SizedBox(
          height: 52,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: _brandColor, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
            icon: const Icon(Icons.arrow_forward_rounded),
            label: Text('${widget.state.t("পরবর্তী ধাপ", "Next")} ($_provider)', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            onPressed: () {
              if (!isValidElevenDigitPhone(_phoneCtrl.text) || _amount < 50) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.state.t('সঠিক ১১ ডিজিটের নম্বর এবং কমপক্ষে ৳৫০ দিন', 'Enter valid number & min ৳50'))));
                return;
              }
              setState(() => _step = 1);
            },
          ),
        ),
      ],
    );
  }

  Widget _providerTile(String key, String bn, Color color, IconData icon) {
    final sel = _provider == key;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _provider = key),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
          decoration: BoxDecoration(
            color: sel ? color : AppColors.cardBg(context),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: sel ? color : Colors.grey.withAlpha(65), width: sel ? 2 : 1),
            boxShadow: sel ? [BoxShadow(color: color.withAlpha(75), blurRadius: 12, offset: const Offset(0, 4))] : [],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: sel ? Colors.white : color, size: 22),
              const SizedBox(width: 8),
              Text(widget.state.isBangla ? '$key ($bn)' : key, style: TextStyle(color: sel ? Colors.white : color, fontWeight: FontWeight.w800, fontSize: 14.5)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildConfirm() {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: AppColors.cardBg(context), borderRadius: BorderRadius.circular(18), border: Border.all(color: _brandColor.withAlpha(80))),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), decoration: BoxDecoration(color: _brandColor, borderRadius: BorderRadius.circular(20)), child: Text('$_provider • $_mode', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12.5))),
                  Text('৳${_amount.toStringAsFixed(0)}', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: _brandColor)),
                ],
              ),
              const Divider(height: 24),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Text('Recipient Number'), Text(_phoneCtrl.text.trim(), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))]),
              const SizedBox(height: 8),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Text('Total Cost'), Text('৳${_amount.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.redAccent))]),
            ],
          ),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _pinCtrl,
          obscureText: true,
          keyboardType: TextInputType.number,
          maxLength: 6,
          decoration: InputDecoration(labelText: widget.state.t('PIN কোড দিন', 'Enter pin code'), prefixIcon: Icon(Icons.key_rounded, color: _brandColor), border: OutlineInputBorder(borderRadius: BorderRadius.circular(14))),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 52,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: _brandColor, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
            icon: const Icon(Icons.send_rounded),
            label: _loading ? const CircularProgressIndicator(color: Colors.white) : Text('${widget.state.t("নিশ্চিত করুন", "Confirm")} $_provider', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            onPressed: _loading ? null : _submit,
          ),
        ),
      ],
    );
  }

  Widget _buildReceipt() {
    final nowStr = (_receipt?['created_at']?.toString() ?? DateTime.now().toIso8601String()).replaceFirst('T', ' ').split('.').first;
    final receiptText = 'AB Telecom $_provider Receipt\nNumber: ${_phoneCtrl.text.trim()}\nType: $_mode\nAmount: ৳${_amount.toStringAsFixed(0)}\nTime: $nowStr';
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: IconButton.filledTonal(
            icon: Icon(Icons.share_rounded, color: _brandColor),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: receiptText));
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.state.t('রিসিট কপি হয়েছে!', 'Receipt copied!'))));
            },
          ),
        ),
        CircleAvatar(radius: 36, backgroundColor: _brandColor, child: const Icon(Icons.check_rounded, size: 46, color: Colors.white)),
        const SizedBox(height: 14),
        Center(child: Text('$_provider ${widget.state.t("রিকোয়েস্ট পাঠানো হয়েছে!", "Request Sent!")}', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: _brandColor))),
        const SizedBox(height: 16),
        Card(
          child: Column(
            children: [
              ListTile(title: const Text('Provider'), trailing: Text('$_provider ($_mode)', style: const TextStyle(fontWeight: FontWeight.w700))),
              ListTile(title: const Text('Number'), trailing: Text(_phoneCtrl.text.trim(), style: const TextStyle(fontWeight: FontWeight.w700))),
              ListTile(title: const Text('Amount'), trailing: Text('৳${_amount.toStringAsFixed(0)}', style: const TextStyle(fontWeight: FontWeight.w700))),
              ListTile(title: const Text('Time'), trailing: Text(nowStr, style: const TextStyle(fontSize: 12.5))),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            if (!widget.embeddedInTab) Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(context), child: Text(widget.state.t('হোমে ফিরুন', 'Back to home')))),
            if (!widget.embeddedInTab) const SizedBox(width: 10),
            Expanded(
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: _brandColor, foregroundColor: Colors.white),
                onPressed: () {
                  _phoneCtrl.clear();
                  _amountCtrl.clear();
                  _pinCtrl.clear();
                  setState(() => _step = 0);
                },
                child: Text(widget.state.t('নতুন লেনদেন', 'New Request')),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
