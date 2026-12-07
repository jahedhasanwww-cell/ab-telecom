import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/api_service.dart';
import '../core/app_state.dart';

Future<Map<String, dynamic>?> executeAnimatedRequest({
  required BuildContext context,
  required ApiService api,
  required AppState state,
  required String title,
  required String subtitle,
  required Future<Map<String, dynamic>> Function() action,
  Color accentColor = AppColors.primaryBlue,
}) async {
  return showDialog<Map<String, dynamic>?>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => _AnimatedRequestDialog(
      api: api,
      state: state,
      title: title,
      subtitle: subtitle,
      action: action,
      accentColor: accentColor,
    ),
  );
}

class _AnimatedRequestDialog extends StatefulWidget {
  final ApiService api;
  final AppState state;
  final String title;
  final String subtitle;
  final Future<Map<String, dynamic>> Function() action;
  final Color accentColor;

  const _AnimatedRequestDialog({
    required this.api,
    required this.state,
    required this.title,
    required this.subtitle,
    required this.action,
    required this.accentColor,
  });

  @override
  State<_AnimatedRequestDialog> createState() => _AnimatedRequestDialogState();
}

class _AnimatedRequestDialogState extends State<_AnimatedRequestDialog> with TickerProviderStateMixin {
  late final AnimationController _pulseCtrl;
  late final AnimationController _barCtrl;
  late final AnimationController _doneCtrl;

  String _phase = 'SENDING'; // SENDING, SUCCESS, ERROR
  Map<String, dynamic>? _result;
  String _errorMsg = '';

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);
    _barCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500))..repeat();
    _doneCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
    _run();
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _barCtrl.dispose();
    _doneCtrl.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    try {
      final res = await widget.action();
      await Future.delayed(const Duration(milliseconds: 420));
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      SystemSound.play(SystemSoundType.click);
      setState(() {
        _result = res;
        _phase = 'SUCCESS';
      });
      _doneCtrl.forward();
    } catch (e) {
      if (!mounted) return;
      HapticFeedback.vibrate();
      setState(() {
        _errorMsg = widget.api.extractError(e);
        _phase = 'ERROR';
      });
      _doneCtrl.forward();
    }
  }

  @override
  Widget build(BuildContext context) {
    final orderObj = _result?['order'] is Map ? Map<String, dynamic>.from(_result!['order']) : _result;
    final orderNo = toIntSafe(orderObj?['order_no']);
    final msg = _result?['message']?.toString() ?? '';

    return PopScope(
      canPop: _phase != 'SENDING',
      child: Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_phase == 'SENDING') ...[
                AnimatedBuilder(
                  animation: _pulseCtrl,
                  builder: (_, __) {
                    final sc = 0.94 + (_pulseCtrl.value * 0.12);
                    return Transform.scale(
                      scale: sc,
                      child: Container(
                        width: 78,
                        height: 78,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(colors: [widget.accentColor, AppColors.emerald]),
                          boxShadow: [BoxShadow(color: widget.accentColor.withAlpha(110), blurRadius: 22, spreadRadius: 2)],
                        ),
                        child: const Icon(Icons.rocket_launch_rounded, color: Colors.white, size: 36),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 18),
                Text(widget.title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                const SizedBox(height: 6),
                Text(widget.subtitle, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: Colors.grey.shade500, fontWeight: FontWeight.w600)),
                const SizedBox(height: 18),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    height: 12,
                    child: AnimatedBuilder(
                      animation: _barCtrl,
                      builder: (_, __) => LinearProgressIndicator(
                        value: null,
                        backgroundColor: widget.accentColor.withAlpha(35),
                        color: Color.lerp(widget.accentColor, AppColors.emerald, _barCtrl.value),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  widget.state.t('নিরাপদ সার্ভারে রিকোয়েস্ট পাঠানো হচ্ছে...', 'Sending request securely to server...'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: widget.accentColor),
                ),
              ] else if (_phase == 'SUCCESS') ...[
                ScaleTransition(
                  scale: CurvedAnimation(parent: _doneCtrl, curve: Curves.elasticOut),
                  child: Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(colors: [Color(0xFF059669), Color(0xFF34D399)]),
                      boxShadow: [BoxShadow(color: AppColors.emerald.withAlpha(115), blurRadius: 24, spreadRadius: 3)],
                    ),
                    child: const Icon(Icons.check_rounded, color: Colors.white, size: 48),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  widget.state.t('রিকোয়েস্ট সফলভাবে পাঠানো হয়েছে!', 'Request Sent Successfully!'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 18.5, fontWeight: FontWeight.w900, color: AppColors.emerald),
                ),
                const SizedBox(height: 8),
                if (orderNo > 0)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(color: AppColors.primaryBlue.withAlpha(24), borderRadius: BorderRadius.circular(20), border: Border.all(color: AppColors.primaryBlue.withAlpha(80))),
                    child: Text('Order ID: #AB-$orderNo', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: AppColors.primaryBlue)),
                  ),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: AppColors.emerald.withAlpha(20), borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.emerald.withAlpha(70))),
                  child: Text(
                    msg.isNotEmpty ? msg : '${widget.subtitle}\n${widget.state.t("হিস্টরি ট্যাবে লাইভ স্ট্যাটাস দেখতে পারবেন।", "Track live status in History.")}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, height: 1.45),
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: AppColors.emerald, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                    icon: const Icon(Icons.done_all_rounded),
                    label: Text(widget.state.t('ঠিক আছে (Done)', 'Done'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                    onPressed: () => Navigator.pop(context, _result),
                  ),
                ),
              ] else ...[
                ScaleTransition(
                  scale: CurvedAnimation(parent: _doneCtrl, curve: Curves.easeOutBack),
                  child: Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(colors: [Color(0xFFDC2626), Color(0xFFF97316)]),
                      boxShadow: [BoxShadow(color: Colors.redAccent.withAlpha(105), blurRadius: 20, spreadRadius: 2)],
                    ),
                    child: const Icon(Icons.priority_high_rounded, color: Colors.white, size: 46),
                  ),
                ),
                const SizedBox(height: 16),
                Text(widget.state.t('রিকোয়েস্ট পাঠানো যায়নি', 'Request Failed'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Colors.redAccent)),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Colors.redAccent.withAlpha(20), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.redAccent.withAlpha(80))),
                  child: Text(_errorMsg, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.redAccent)),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(foregroundColor: Colors.redAccent, side: const BorderSide(color: Colors.redAccent), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                    onPressed: () => Navigator.pop(context, null),
                    child: Text(widget.state.t('বন্ধ করুন', 'Close'), style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
