import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/api_service.dart';
import '../core/app_state.dart';
import '../widgets/animated_logo.dart';

class WaveClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final path = Path();
    path.lineTo(0, size.height - 38);
    path.quadraticBezierTo(size.width * 0.25, size.height, size.width * 0.55, size.height - 24);
    path.quadraticBezierTo(size.width * 0.82, size.height - 44, size.width, size.height - 16);
    path.lineTo(size.width, 0);
    path.close();
    return path;
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

class LoginScreen extends StatefulWidget {
  final ApiService api;
  final AppState state;
  final VoidCallback onLoggedIn;
  const LoginScreen({super.key, required this.api, required this.state, required this.onLoggedIn});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _phoneCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _obscure = true;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadPublic();
  }

  Future<void> _loadPublic() async {
    try {
      widget.api.warmUpServer();
      final pub = await widget.api.getPublicConfig();
      if (mounted) {
        widget.state.updatePublic(pub);
        setState(() {});
      }
    } catch (_) {}
  }

  Future<void> _login({String? twoStepPin}) async {
    setState(() { _loading = true; _error = null; });
    try {
      final res = await widget.api.login(_phoneCtrl.text, _passCtrl.text, pin: twoStepPin);
      if (res['requiresPin'] == true) {
        if (mounted) {
          setState(() => _loading = false);
          _showTwoStepPinDialog(res['message']?.toString() ?? 'Two-Step PIN দিন');
        }
        return;
      }
      widget.onLoggedIn();
    } catch (e) {
      setState(() => _error = widget.api.extractError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showTwoStepPinDialog(String msg) {
    final pinCtrl = TextEditingController();
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Row(children: [const Icon(Icons.verified_user_rounded, color: AppColors.primaryBlue), const SizedBox(width: 8), Text(widget.state.t('টু-স্টেপ ভেরিফিকেশন', 'Two-Step Verification'))]),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(msg, style: const TextStyle(fontSize: 13)),
            const SizedBox(height: 12),
            TextField(controller: pinCtrl, obscureText: true, keyboardType: TextInputType.number, maxLength: 6, decoration: InputDecoration(labelText: widget.state.t('আপনার গোপন PIN কোড', 'Your Secret PIN'), border: const OutlineInputBorder())),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(widget.state.t('বাতিল', 'Cancel'))),
          ElevatedButton(
            onPressed: () {
              final p = pinCtrl.text.trim();
              if (p.length < 4) return;
              Navigator.pop(ctx);
              _login(twoStepPin: p);
            },
            child: Text(widget.state.t('যাচাই করুন', 'Verify')),
          ),
        ],
      ),
    );
  }

  Future<void> _openUrl(String url) async {
    if (url.isEmpty) return;
    final uri = Uri.tryParse(url);
    if (uri != null) await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  void _showForgotDialog() {
    final c = TextEditingController(text: _phoneCtrl.text.replaceAll(RegExp(r'\D'), ''));
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(widget.state.t('পাসওয়ার্ড / PIN ভুলে গেছেন?', 'Forgot Password / PIN?')),
        content: TextField(controller: c, keyboardType: TextInputType.phone, inputFormatters: phoneInputFormatters(), decoration: InputDecoration(labelText: widget.state.t('আপনার ১১ ডিজিটের মোবাইল নম্বর', 'Your 11-Digit Mobile Number'), border: const OutlineInputBorder())),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(widget.state.t('বাতিল', 'Cancel'))),
          ElevatedButton(
            onPressed: () async {
              if (!isValidElevenDigitPhone(c.text)) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.state.t('সঠিক ১১ ডিজিটের মোবাইল নম্বর দিন', 'Enter exact 11-digit number'))));
                return;
              }
              try {
                final msg = await widget.api.forgotPin(c.text);
                if (mounted) { Navigator.pop(context); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg))); }
              } catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.api.extractError(e))));
              }
            },
            child: Text(widget.state.t('রিকোয়েস্ট পাঠান', 'Send Request')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.state.helpline;
    return Scaffold(
      body: SingleChildScrollView(
        child: Column(
          children: [
            ClipPath(
              clipper: WaveClipper(),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(24, 62, 24, 54),
                decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [AppColors.deepNavy, AppColors.primaryBlue, AppColors.emerald])),
                child: Column(
                  children: [
                    AnimatedUserLogo(size: 100, customLogoUrl: widget.state.brandLogoUrl),
                    const SizedBox(height: 16),
                    Text(widget.state.appName, style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: 0.8)),
                    const SizedBox(height: 4),
                    Text(widget.state.t('নিরাপদ রিচার্জ, বিকাশ/নগদ ও ডিজিটাল শপ', 'Smart Recharge, bKash/Nagad & Digital Shop'), style: TextStyle(color: Colors.white.withAlpha(215), fontSize: 12.5)),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _phoneCtrl,
                    keyboardType: TextInputType.phone,
                    inputFormatters: phoneInputFormatters(),
                    decoration: InputDecoration(labelText: widget.state.t('মোবাইল নম্বর (১১ ডিজিট)', 'Mobile number (11 digits)'), hintText: '01700000000', prefixIcon: const Icon(Icons.phone_in_talk_rounded, color: AppColors.primaryBlue), filled: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(14))),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _passCtrl,
                    obscureText: _obscure,
                    decoration: InputDecoration(labelText: widget.state.t('পাসওয়ার্ড', 'Password'), prefixIcon: const Icon(Icons.lock_rounded, color: AppColors.primaryBlue), suffixIcon: IconButton(icon: Icon(_obscure ? Icons.visibility_off_rounded : Icons.visibility_rounded), onPressed: () => setState(() => _obscure = !_obscure)), filled: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(14))),
                  ),
                  Align(alignment: Alignment.centerRight, child: TextButton(onPressed: _showForgotDialog, child: Text(widget.state.t('পাসওয়ার্ড/পিন ভুলে গেছেন?', 'Forgot password/pin ?')))),
                  if (_error != null)
                    Container(margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: Colors.red.withAlpha(24), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.red.withAlpha(90))), child: Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 13))),
                  SizedBox(
                    height: 52,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: AppColors.primaryBlue, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), elevation: 3),
                      onPressed: _loading ? null : _login,
                      child: _loading ? Row(mainAxisAlignment: MainAxisAlignment.center, children: [const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)), const SizedBox(width: 10), Text(widget.state.t('সার্ভার কানেক্ট হচ্ছে...', 'Connecting...'), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700))]) : Text(widget.state.t('লগইন করুন', 'Login'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(widget.state.t('নতুন ইউজার? ', 'New User? ')),
                      GestureDetector(
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SignUpScreen(api: widget.api, state: widget.state, onSignedUp: widget.onLoggedIn))),
                        child: Text(widget.state.t('সাইন আপ করুন', 'Sign Up'), style: const TextStyle(color: AppColors.emerald, fontWeight: FontWeight.w800)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 26),
                  Row(children: [const Expanded(child: Divider()), Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Text(widget.state.t('হেল্পলাইন', 'Helpline'), style: TextStyle(color: Colors.grey.shade600, fontWeight: FontWeight.w600))), const Expanded(child: Divider())]),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      _helplineCard('WhatsApp', Icons.chat_rounded, const Color(0xFF25D366), () => _openUrl(h['whatsapp'] ?? 'https://wa.me/8801700000000')),
                      const SizedBox(width: 10),
                      _helplineCard('Telegram', Icons.send_rounded, const Color(0xFF0088CC), () => _openUrl(h['telegram'] ?? 'https://t.me/abtelecom')),
                      const SizedBox(width: 10),
                      _helplineCard('Facebook', Icons.facebook_rounded, const Color(0xFF1877F2), () => _openUrl(h['facebook'] ?? 'https://facebook.com')),
                      const SizedBox(width: 10),
                      _helplineCard('Helpline', Icons.support_agent_rounded, AppColors.primaryBlue, () => _openUrl('tel:${h['phone'] ?? '+8801700000000'}')),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _helplineCard(String label, IconData icon, Color color, VoidCallback onTap) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
          decoration: BoxDecoration(color: AppColors.cardBg(context), borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.cardBorder(context)), boxShadow: [BoxShadow(color: Colors.black.withAlpha(12), blurRadius: 8, offset: const Offset(0, 3))]),
          child: Column(children: [Container(padding: const EdgeInsets.all(9), decoration: BoxDecoration(color: color.withAlpha(28), borderRadius: BorderRadius.circular(10)), child: Icon(icon, color: color, size: 22)), const SizedBox(height: 6), Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis)]),
        ),
      ),
    );
  }
}

class SignUpScreen extends StatefulWidget {
  final ApiService api;
  final AppState state;
  final VoidCallback onSignedUp;
  const SignUpScreen({super.key, required this.api, required this.state, required this.onSignedUp});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _pass = TextEditingController();
  final _pin = TextEditingController();
  bool _loading = false;
  String? _err;

  Future<void> _submit() async {
    if (!isValidElevenDigitPhone(_phone.text)) {
      setState(() => _err = widget.state.t('সঠিক ১১ ডিজিটের মোবাইল নম্বর দিন (যেমন: 017XXXXXXXX)', 'Enter exact 11-digit mobile number'));
      return;
    }
    setState(() { _loading = true; _err = null; });
    try {
      await widget.api.register(fullName: _name.text, phone: _phone.text, password: _pass.text, pin: _pin.text);
      if (mounted) { Navigator.pop(context); widget.onSignedUp(); }
    } catch (e) {
      setState(() => _err = widget.api.extractError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.state.t('নতুন অ্যাকাউন্ট তৈরি করুন', 'Create New Account'))),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(child: AnimatedUserLogo(size: 84, continuousShimmer: false, customLogoUrl: widget.state.brandLogoUrl)),
          const SizedBox(height: 20),
          TextField(controller: _name, decoration: InputDecoration(labelText: widget.state.t('পূর্ণ নাম', 'Full Name'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))),
          const SizedBox(height: 12),
          TextField(controller: _phone, keyboardType: TextInputType.phone, inputFormatters: phoneInputFormatters(), decoration: InputDecoration(labelText: widget.state.t('মোবাইল নম্বর (১১ ডিজিট)', 'Mobile Number (11 digits)'), hintText: '01XXXXXXXXX', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))),
          const SizedBox(height: 12),
          TextField(controller: _pass, obscureText: true, decoration: InputDecoration(labelText: widget.state.t('পাসওয়ার্ড (কমপক্ষে ৬ অক্ষর)', 'Password (min 6 chars)'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))),
          const SizedBox(height: 12),
          TextField(controller: _pin, obscureText: true, keyboardType: TextInputType.number, maxLength: 6, decoration: InputDecoration(labelText: widget.state.t('লেনদেনের PIN (৪-৬ ডিজিট)', 'Transaction PIN (4-6 digits)'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))),
          if (_err != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(_err!, style: const TextStyle(color: Colors.red))),
          SizedBox(
            height: 50,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.emerald, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              onPressed: _loading ? null : _submit,
              child: _loading ? const CircularProgressIndicator(color: Colors.white) : Text(widget.state.t('নিবন্ধন সম্পন্ন করুন', 'Sign Up'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
    );
  }
}
