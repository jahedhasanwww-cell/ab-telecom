import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:uuid/uuid.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/primary_button.dart';
import 'request_success_screen.dart';

class RequestFlowScreen extends StatefulWidget {
  final ApiService api;
  final double availableBalanceMajor;

  const RequestFlowScreen({
    super.key,
    required this.api,
    required this.availableBalanceMajor,
  });

  @override
  State<RequestFlowScreen> createState() => _RequestFlowScreenState();
}

class _RequestFlowScreenState extends State<RequestFlowScreen> {
  int _step = 0; // 0 = Recipient, 1 = Amount, 2 = Confirm
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  final String _idempotencyKey = const Uuid().v4();

  static const double _feeMajor = 5.0; // ৳ 5.00

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }
  bool _submitting = false;
  String? _error;

  String get _stepHeader {
    switch (_step) {
      case 0:
        return 'step_1_title'.tr();
      case 1:
        return 'step_2_title'.tr();
      default:
        return 'step_3_title'.tr();
    }
  }

  double get _enteredAmount => double.tryParse(_amountCtrl.text.trim()) ?? 0.0;
  double get _totalPayable => _enteredAmount + _feeMajor;

  void _nextStep() {
    setState(() => _error = null);
    if (_step == 0) {
      if (_nameCtrl.text.trim().isEmpty || _phoneCtrl.text.trim().length < 10) {
        setState(() => _error = 'সঠিক প্রাপকের নাম ও মোবাইল নম্বর লিখুন');
        return;
      }
      setState(() => _step = 1);
    } else if (_step == 1) {
      if (_enteredAmount < 1) {
        setState(() => _error = 'সঠিক পরিমাণ লিখুন (সর্বনিম্ন ৳ ১.০০)');
        return;
      }
      if (_totalPayable > widget.availableBalanceMajor) {
        final formattedBal = NumberFormat('#,##0.00').format(widget.availableBalanceMajor);
        setState(() {
          _error = 'insufficient_balance_msg'.tr(namedArgs: {'balance': formattedBal});
        });
        return;
      }
      setState(() => _step = 2);
    }
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final amountMinor = (_enteredAmount * 100).round();
      await widget.api.createTransferRequest(
        idempotencyKey: _idempotencyKey,
        recipientName: _nameCtrl.text,
        recipientPhone: _phoneCtrl.text,
        amountMinor: amountMinor,
        note: _noteCtrl.text,
      );

      if (!mounted) return;
      final done = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => RequestSuccessScreen(
            recipientName: _nameCtrl.text.trim(),
            amountMajor: _enteredAmount,
          ),
        ),
      );
      if (mounted) Navigator.of(context).pop(done ?? true);
    } catch (e) {
      setState(() => _error = ApiService.extractErrorMessage(e));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final progress = (_step + 1) / 3.0;
    return Scaffold(
      appBar: AppBar(title: Text('send_money'.tr())),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_stepHeader, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: progress, minHeight: 8, borderRadius: BorderRadius.circular(8)),
            const SizedBox(height: 24),
            if (_step == 0) ...[
              TextField(
                controller: _nameCtrl,
                decoration: InputDecoration(labelText: 'recipient_name'.tr()),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(labelText: 'recipient_phone'.tr(), hintText: '+88017XXXXXXXX'),
              ),
            ] else if (_step == 1) ...[
              TextField(
                controller: _amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: 'amount'.tr(), prefixText: '৳ '),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _noteCtrl,
                decoration: InputDecoration(labelText: 'note_optional'.tr()),
              ),
              const SizedBox(height: 12),
              Text(
                '${'current_balance'.tr()}: ৳ ${NumberFormat('#,##0.00').format(widget.availableBalanceMajor)}',
                style: const TextStyle(color: AppTheme.positiveGreen, fontWeight: FontWeight.w600),
              ),
            ] else ...[
              Text('review_before_confirm'.tr(), style: const TextStyle(fontWeight: FontWeight.w500)),
              const SizedBox(height: 14),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      _row('recipient_name'.tr(), _nameCtrl.text.trim()),
                      _row('recipient_phone'.tr(), _phoneCtrl.text.trim()),
                      const Divider(height: 22),
                      _row('amount'.tr(), '৳ ${_enteredAmount.toStringAsFixed(2)}'),
                      _row('fee'.tr(), '৳ ${_feeMajor.toStringAsFixed(2)}'),
                      const Divider(height: 22),
                      _row(
                        'total_payable'.tr(),
                        '৳ ${_totalPayable.toStringAsFixed(2)}',
                        bold: true,
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.rejectedRed.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.rejectedRed.withOpacity(0.4)),
                ),
                child: Text(_error!, style: const TextStyle(color: AppTheme.rejectedRed, fontWeight: FontWeight.w600)),
              ),
            ],
            const Spacer(),
            Row(
              children: [
                if (_step > 0) ...[
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _submitting ? null : () => setState(() => _step -= 1),
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                      child: Text('back'.tr()),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  flex: 2,
                  child: PrimaryButton(
                    label: _step == 2 ? 'confirm_submit'.tr() : 'next'.tr(),
                    loading: _submitting,
                    icon: _step == 2 ? Icons.send_rounded : Icons.arrow_forward_rounded,
                    onPressed: _step == 2 ? _submit : _nextStep,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label),
          Text(value, style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.w500)),
        ],
      ),
    );
  }
}
