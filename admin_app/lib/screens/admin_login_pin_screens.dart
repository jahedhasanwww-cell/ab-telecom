import 'package:flutter/material.dart';
import '../core/admin_api.dart';
import '../core/admin_state.dart';
import '../widgets/animated_admin_logo.dart';

// Step 1: Secure Admin Login (NO Sign Up button, ADMIN-only server enforcement)
class AdminLoginScreen extends StatefulWidget {
  final AdminApi api;
  final AdminState state;
  final VoidCallback onPasswordVerified;
  const AdminLoginScreen({super.key, required this.api, required this.state, required this.onPasswordVerified});

  @override
  State<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends State<AdminLoginScreen> {
  final _idCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _obscure = true;
  bool _loading = false;
  String? _error;

  Future<void> _submit() async {
    setState(() { _loading = true; _error = null; });
    try {
      final res = await widget.api.login(_idCtrl.text, _passCtrl.text);
      if (res['user'] is Map) {
        widget.state.adminUser = Map<String, dynamic>.from(res['user']);
      }
      widget.onPasswordVerified();
    } catch (e) {
      setState(() => _error = widget.api.extractError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF0A2E8A), AdminColors.brightBlue, Color(0xFF0096D6)]),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(child: AnimatedAdminLogo(size: 130)),
                    const SizedBox(height: 20),
                    const Center(child: Text('AB TELECOM ADMIN', style: TextStyle(color: Colors.white, fontSize: 23, fontWeight: FontWeight.w900, letterSpacing: 1.5))),
                    const SizedBox(height: 6),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        decoration: BoxDecoration(color: AdminColors.gold.withAlpha(32), borderRadius: BorderRadius.circular(20), border: Border.all(color: AdminColors.gold.withAlpha(110))),
                        child: Text(widget.state.t('সুরক্ষিত অ্যাডমিন প্রবেশ (ধাপ ১/২)', 'Secured Admin Access (Step 1/2)'), style: const TextStyle(color: AdminColors.gold, fontSize: 12, fontWeight: FontWeight.w700)),
                      ),
                    ),
                    const SizedBox(height: 28),
                    TextField(
                      controller: _idCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        labelText: widget.state.t('অ্যাডমিন মোবাইল বা ইমেইল', 'Admin Mobile or Email'),
                        labelStyle: const TextStyle(color: Colors.white70),
                        hintText: '01800000000',
                        hintStyle: const TextStyle(color: Colors.white38),
                        prefixIcon: const Icon(Icons.admin_panel_settings_rounded, color: AdminColors.gold),
                        filled: true,
                        fillColor: Colors.white.withAlpha(16),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _passCtrl,
                      obscureText: _obscure,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        labelText: widget.state.t('অ্যাডমিন পাসওয়ার্ড', 'Admin Password'),
                        labelStyle: const TextStyle(color: Colors.white70),
                        prefixIcon: const Icon(Icons.lock_rounded, color: AdminColors.gold),
                        suffixIcon: IconButton(icon: Icon(_obscure ? Icons.visibility_off : Icons.visibility, color: Colors.white70), onPressed: () => setState(() => _obscure = !_obscure)),
                        filled: true,
                        fillColor: Colors.white.withAlpha(16),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (_error != null)
                      Container(
                        margin: const EdgeInsets.only(bottom: 14),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: Colors.redAccent.withAlpha(35), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.redAccent)),
                        child: Text(_error!, style: const TextStyle(color: Colors.redAccent, fontSize: 13)),
                      ),
                    SizedBox(
                      height: 52,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: AdminColors.gold, foregroundColor: AdminColors.navy, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                        icon: const Icon(Icons.verified_user_rounded),
                        label: _loading
                            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(color: AdminColors.navy, strokeWidth: 2.5))
                            : Text(widget.state.t('অ্যাডমিন লগইন', 'Admin Login'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                        onPressed: _loading ? null : _submit,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      widget.state.t('সতর্কতা: ৫ বার ভুল পাসওয়ার্ডে অ্যাকাউন্ট লক হবে।', 'Notice: 5 failed password attempts trigger automatic lockout.'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white54, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// Step 2: Executive Admin PIN Lock Screen (Required on Login & App Resume)
class AdminPinLockScreen extends StatefulWidget {
  final AdminApi api;
  final AdminState state;
  final VoidCallback onUnlocked;
  final VoidCallback onForceLogout;
  const AdminPinLockScreen({super.key, required this.api, required this.state, required this.onUnlocked, required this.onForceLogout});

  @override
  State<AdminPinLockScreen> createState() => _AdminPinLockScreenState();
}

class _AdminPinLockScreenState extends State<AdminPinLockScreen> {
  final _pinCtrl = TextEditingController();
  bool _loading = false;
  bool _canBio = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initBio();
  }

  Future<void> _initBio() async {
    if (!widget.state.biometricEnabled) return;
    final ok = await NativeAdminSecurity.canBiometric();
    if (mounted) {
      setState(() => _canBio = ok);
      if (ok) {
        Future.delayed(const Duration(milliseconds: 350), _tryBiometric);
      }
    }
  }

  Future<void> _tryBiometric() async {
    final authed = await NativeAdminSecurity.authenticateBiometric(
      title: 'AB Telecom Admin',
      subtitle: widget.state.t('ফিঙ্গারপ্রিন্ট বা ফেস লক দিয়ে আনলক করুন', 'Unlock Admin Console with Biometrics'),
    );
    if (authed && mounted) {
      widget.onUnlocked();
    }
  }

  Future<void> _verify() async {
    setState(() { _loading = true; _error = null; });
    try {
      final ok = await widget.api.verifyPin(_pinCtrl.text.trim());
      if (ok) widget.onUnlocked();
    } catch (e) {
      setState(() => _error = widget.api.extractError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF0A2E8A), AdminColors.brightBlue, Color(0xFF0096D6)]),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(child: AnimatedAdminLogo(size: 100)),
                    const SizedBox(height: 18),
                    Text(widget.state.t('অ্যাডমিন PIN লক (ধাপ ২/২)', 'Admin PIN Lock (Step 2/2)'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    Text(widget.state.t('ড্যাশবোর্ড আনলক করতে আপনার গোপন PIN দিন', 'Enter your secret Admin PIN to unlock console'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 13)),
                    const SizedBox(height: 24),
                    TextField(
                      controller: _pinCtrl,
                      obscureText: true,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 24, letterSpacing: 10, fontWeight: FontWeight.w800),
                      decoration: InputDecoration(
                        hintText: '••••',
                        hintStyle: const TextStyle(color: Colors.white38, letterSpacing: 10),
                        filled: true,
                        fillColor: Colors.white.withAlpha(18),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onSubmitted: (_) => _verify(),
                    ),
                    if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.redAccent))),
                    SizedBox(
                      height: 50,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: AdminColors.gold, foregroundColor: AdminColors.navy, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                        icon: const Icon(Icons.lock_open_rounded),
                        label: _loading ? const CircularProgressIndicator(color: AdminColors.navy) : Text(widget.state.t('আনলক করুন', 'Unlock Panel'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                        onPressed: _loading ? null : _verify,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (_canBio) ...[
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 48,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AdminColors.gold,
                              side: const BorderSide(color: AdminColors.gold, width: 1.4),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            icon: const Icon(Icons.fingerprint_rounded, size: 24),
                            label: Text(widget.state.t('ফিঙ্গারপ্রিন্ট / বায়োমেট্রিক আনলক', 'Unlock with Fingerprint / Face'), style: const TextStyle(fontWeight: FontWeight.w800)),
                            onPressed: _tryBiometric,
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      TextButton(
                      onPressed: () async {
                        await widget.api.logout();
                        widget.onForceLogout();
                      },
                      child: Text(widget.state.t('অন্য অ্যাকাউন্টে লগইন / লগআউট', 'Switch Account / Logout'), style: const TextStyle(color: Colors.white70)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
