import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import '../services/api_service.dart';
import '../services/security_service.dart';
import 'login_screen.dart';
import 'pin_lock_screen.dart';

class SettingsScreen extends StatefulWidget {
  final ApiService api;
  final VoidCallback onToggleTheme;
  final Future<void> Function() onBalanceChanged;

  const SettingsScreen({
    super.key,
    required this.api,
    required this.onToggleTheme,
    required this.onBalanceChanged,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final SecurityService _security = SecurityService();
  bool _biometric = false;
  bool _hasPin = false;

  @override
  void initState() {
    super.initState();
    _loadSecurityFlags();
  }

  Future<void> _loadSecurityFlags() async {
    final bio = await _security.isBiometricEnabled();
    final pin = await _security.hasPin();
    if (mounted) {
      setState(() {
        _biometric = bio;
        _hasPin = pin;
      });
    }
  }

  Future<void> _sandboxTopup() async {
    try {
      await widget.api.topupSandbox(amountMinor: 500_000); // ৳5,000.00
      await widget.onBalanceChanged();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('স্যান্ডবক্স কার্ড (4242) দিয়ে ৳ ৫,০০০.০০ যোগ হয়েছে')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ApiService.extractErrorMessage(e))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isBn = context.locale.languageCode == 'bn';
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: SwitchListTile(
            title: Text('language'.tr()),
            subtitle: Text(isBn ? 'বাংলা (BN)' : 'English (EN)'),
            value: isBn,
            onChanged: (val) => context.setLocale(val ? const Locale('bn') : const Locale('en')),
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
            leading: const Icon(Icons.pin_rounded),
            title: const Text('৪-ডিজিট PIN লক'),
            subtitle: Text(_hasPin ? 'সক্রিয় আছে (পরিবর্তন করতে ট্যাপ করুন)' : 'সেট করা হয়নি'),
            trailing: _hasPin
                ? TextButton(
                    onPressed: () async {
                      await _security.clearPin();
                      _loadSecurityFlags();
                    },
                    child: const Text('মুছুন'),
                  )
                : null,
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => PinLockScreen(
                    setupMode: true,
                    onUnlocked: () {
                      Navigator.of(context).pop();
                      _loadSecurityFlags();
                    },
                  ),
                ),
              );
            },
          ),
        ),
        Card(
          child: SwitchListTile(
            title: Text('biometric_lock'.tr()),
            value: _biometric,
            onChanged: (val) async {
              await _security.setBiometricEnabled(val);
              setState(() => _biometric = val);
            },
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.credit_card_rounded),
            title: Text('sandbox_topup'.tr()),
            subtitle: const Text('Stripe Test Card 4242 (+৳ 5,000.00)'),
            onTap: _sandboxTopup,
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: ListTile(
            leading: const Icon(Icons.logout_rounded, color: Colors.red),
            title: Text('logout'.tr(), style: const TextStyle(color: Colors.red)),
            onTap: () async {
              await widget.api.logout();
              if (!mounted) return;
              Navigator.of(context).pushAndRemoveUntil(
                MaterialPageRoute(
                  builder: (_) => LoginScreen(api: widget.api, onToggleTheme: widget.onToggleTheme),
                ),
                (_) => false,
              );
            },
          ),
        ),
      ],
    );
  }
}
