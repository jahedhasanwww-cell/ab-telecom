import 'package:flutter/material.dart';
import '../services/security_service.dart';
import '../theme/app_theme.dart';

class PinLockScreen extends StatefulWidget {
  final bool setupMode;
  final VoidCallback onUnlocked;

  const PinLockScreen({
    super.key,
    required this.onUnlocked,
    this.setupMode = false,
  });

  @override
  State<PinLockScreen> createState() => _PinLockScreenState();
}

class _PinLockScreenState extends State<PinLockScreen> {
  final SecurityService _security = SecurityService();
  String _pin = '';
  String? _error;
  bool _biometricAvailable = false;

  @override
  void initState() {
    super.initState();
    if (!widget.setupMode) {
      _security.isBiometricEnabled().then((enabled) async {
        if (!mounted) return;
        setState(() => _biometricAvailable = enabled);
        if (enabled) {
          final ok = await _security.authenticateBiometric();
          if (ok && mounted) widget.onUnlocked();
        }
      });
    }
  }

  Future<void> _onDigit(String digit) async {
    if (_pin.length >= 4) return;
    setState(() {
      _pin += digit;
      _error = null;
    });
    if (_pin.length == 4) {
      if (widget.setupMode) {
        await _security.savePin(_pin);
        if (mounted) widget.onUnlocked();
      } else {
        final ok = await _security.verifyPin(_pin);
        if (ok) {
          if (mounted) widget.onUnlocked();
        } else {
          setState(() {
            _pin = '';
            _error = 'ভুল ৪-ডিজিট PIN। আবার চেষ্টা করুন।';
          });
        }
      }
    }
  }

  void _onBackspace() {
    if (_pin.isNotEmpty) {
      setState(() => _pin = _pin.substring(0, _pin.length - 1));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.setupMode ? '৪-ডিজিট PIN সেট করুন' : 'অ্যাপ আনলক করুন')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.lock_rounded, size: 52, color: AppTheme.primaryNavy),
            const SizedBox(height: 14),
            Text(
              widget.setupMode ? 'নতুন ৪-ডিজিট PIN লিখুন' : 'আপনার ৪-ডিজিট PIN দিন',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 22),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(4, (i) {
                final filled = i < _pin.length;
                return Container(
                  margin: const EdgeInsets.symmetric(horizontal: 10),
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: filled ? AppTheme.primaryNavy : Colors.grey.shade400,
                  ),
                );
              }),
            ),
            if (_error != null) ...[
              const SizedBox(height: 14),
              Text(_error!, style: const TextStyle(color: AppTheme.rejectedRed, fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: 30),
            for (final row in [
              ['1', '2', '3'],
              ['4', '5', '6'],
              ['7', '8', '9'],
            ])
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: row.map((d) => _keyBtn(d, () => _onDigit(d))).toList(),
              ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _biometricAvailable
                    ? IconButton(
                        iconSize: 32,
                        icon: const Icon(Icons.fingerprint_rounded),
                        onPressed: () async {
                          final ok = await _security.authenticateBiometric();
                          if (ok && mounted) widget.onUnlocked();
                        },
                      )
                    : const SizedBox(width: 64),
                _keyBtn('0', () => _onDigit('0')),
                IconButton(
                  iconSize: 28,
                  icon: const Icon(Icons.backspace_outlined),
                  onPressed: _onBackspace,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _keyBtn(String label, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: SizedBox(
        width: 68,
        height: 68,
        child: OutlinedButton(
          onPressed: onTap,
          style: OutlinedButton.styleFrom(shape: const CircleBorder()),
          child: Text(label, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        ),
      ),
    );
  }
}
