import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/app_state.dart';

class AnimatedUserLogo extends StatefulWidget {
  final double size;
  final bool showFullLogo;
  final bool continuousShimmer;
  final String? customLogoUrl;

  const AnimatedUserLogo({super.key, this.size = 110, this.showFullLogo = false, this.continuousShimmer = true, this.customLogoUrl});

  @override
  State<AnimatedUserLogo> createState() => _AnimatedUserLogoState();
}

class _AnimatedUserLogoState extends State<AnimatedUserLogo> with TickerProviderStateMixin {
  late final AnimationController _entryCtrl;
  late final AnimationController _shimmerCtrl;
  late final Animation<double> _scaleAnim;
  late final Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _entryCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 950));
    _scaleAnim = CurvedAnimation(parent: _entryCtrl, curve: Curves.easeOutBack);
    _fadeAnim = CurvedAnimation(parent: _entryCtrl, curve: Curves.easeIn);
    _entryCtrl.forward();
    _shimmerCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));
    if (widget.continuousShimmer) {
      _shimmerCtrl.repeat();
    } else {
      _shimmerCtrl.forward();
    }
  }

  @override
  void dispose() {
    _entryCtrl.dispose();
    _shimmerCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final assetFallback = Image.asset(widget.showFullLogo ? 'assets/images/user_logo.png' : 'assets/images/app_icon.png', fit: BoxFit.contain);
    final customUrl = widget.customLogoUrl?.trim() ?? '';

    return AnimatedBuilder(
      animation: Listenable.merge([_entryCtrl, _shimmerCtrl]),
      builder: (context, child) {
        final pulse = 1.0 + 0.03 * math.sin(_shimmerCtrl.value * 2 * math.pi);
        return FadeTransition(
          opacity: _fadeAnim,
          child: Transform.scale(
            scale: _scaleAnim.value * pulse,
            child: Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                shape: widget.showFullLogo ? BoxShape.rectangle : BoxShape.circle,
                borderRadius: widget.showFullLogo ? BorderRadius.circular(28) : null,
                color: Colors.white,
                boxShadow: [
                  BoxShadow(color: AppColors.primaryBlue.withAlpha(55), blurRadius: 22, spreadRadius: 2, offset: const Offset(0, 8)),
                  BoxShadow(color: AppColors.emerald.withAlpha(45), blurRadius: 16, spreadRadius: 1, offset: const Offset(0, -2)),
                ],
                border: Border.all(
                  color: Color.lerp(AppColors.royalBlue, AppColors.emerald, (math.sin(_shimmerCtrl.value * 2 * math.pi) + 1) / 2)!.withAlpha(110),
                  width: 2.5,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(widget.showFullLogo ? 26 : widget.size),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Padding(
                      padding: EdgeInsets.all(widget.showFullLogo ? 8 : 6),
                      child: customUrl.isNotEmpty ? buildDynamicImage(customUrl, fit: BoxFit.contain, fallback: assetFallback) : assetFallback,
                    ),
                    Positioned.fill(
                      child: FractionalTranslation(
                        translation: Offset(-1.5 + 3.0 * _shimmerCtrl.value, 0),
                        child: Container(
                          width: widget.size * 0.45,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Colors.white.withAlpha(0), Colors.white.withAlpha(90), Colors.white.withAlpha(0)]),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class SplashScreen extends StatefulWidget {
  final AppState state;
  final VoidCallback onComplete;
  const SplashScreen({super.key, required this.state, required this.onComplete});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 2000), () {
      if (mounted) widget.onComplete();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF0A2463), Color(0xFF0E49B5), Color(0xFF0EA66C)])),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedUserLogo(size: 165, showFullLogo: true, customLogoUrl: widget.state.brandLogoUrl),
            const SizedBox(height: 28),
            Text(widget.state.appName.toUpperCase(), style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: 2.2)),
            const SizedBox(height: 8),
            Text('Fast Recharge • bKash/Nagad • Offers • My Shop', style: TextStyle(color: Colors.white.withAlpha(215), fontSize: 13)),
            const SizedBox(height: 36),
            const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2.6, color: Colors.white)),
          ],
        ),
      ),
    );
  }
}

class OnboardingGuideDialog extends StatefulWidget {
  final AppState state;
  const OnboardingGuideDialog({super.key, required this.state});

  @override
  State<OnboardingGuideDialog> createState() => _OnboardingGuideDialogState();
}

class _OnboardingGuideDialogState extends State<OnboardingGuideDialog> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final slides = [
      {
        'icon': Icons.account_balance_wallet_rounded,
        'color': AppColors.primaryBlue,
        'title': widget.state.t('ব্যালেন্স, কয়েন ও অ্যাড ব্যালেন্স', 'Balance, Coins & Add Balance'),
        'body': widget.state.t('হোমপেজের মূল কার্ডে চোখের আইকনে ট্যাপ করলে আপনার আসল ব্যালেন্স দেখতে পাবেন। উপরেই আপনার অর্জিত কয়েন (Coin) দেখাবে এবং Add Balance বাটনে চাপ দিয়ে বিকাশ/নগদে টাকা পাঠিয়ে ব্যালেন্স নিতে পারবেন।', 'Tap the eye icon on the main card to view balance. Check earned Coins right on the card and use Add Balance to top up via bKash/Nagad.'),
      },
      {
        'icon': Icons.bolt_rounded,
        'color': AppColors.bkashPink,
        'title': widget.state.t('মোবাইল রিচার্জ ও বিকাশ/নগদ', 'Mobile Recharge & bKash/Nagad'),
        'body': widget.state.t('কুইক লিংক থেকে রিচার্জ বা বিকাশ/নগদ বেছে নিন। ঠিক ১১ ডিজিটের মোবাইল নম্বর ও পরিমাণ দিয়ে আপনার গোপন PIN চাপলেই রিকোয়েস্ট সাথে সাথে অ্যাডমিনের কাছে চলে যাবে।', 'Select Recharge or bKash/Nagad from Quick Link. Enter an 11-digit number, choose amount, and confirm with your PIN.'),
      },
      {
        'icon': Icons.local_offer_rounded,
        'color': Colors.deepOrange,
        'title': widget.state.t('ডিসকাউন্ট অফার ও মাই শপ', 'Discount Offers & My Shop'),
        'body': widget.state.t('Offer ফোল্ডারে অপারেটর বেছে নিয়ে আকর্ষণীয় মিনিট/ইন্টারনেট প্যাক কিনুন এবং My Shop থেকে পছন্দের প্রোডাক্ট অর্ডার করুন। প্রো (Pro) মেম্বার হলে প্রতিটি কেনাকাটায় অতিরিক্ত ডিসকাউন্ট ও কয়েন পাবেন!', 'Pick an operator in Offer for discounted packs or shop products in My Shop. Pro members get extra flat & percentage discounts plus coin rewards!'),
      },
      {
        'icon': Icons.receipt_long_rounded,
        'color': AppColors.emerald,
        'title': widget.state.t('অফলাইন নোটিফিকেশন ও ছবিসহ রিসিট', 'Offline Alerts & Photo Receipts'),
        'body': widget.state.t('অর্ডার সফল বা বাতিল হলে অ্যাপ বন্ধ থাকলেও ফোনে নোটিফিকেশন পাবেন। হিস্টরির যেকোনো লেনদেনে ক্লিক করলে সম্পূর্ণ রিসিট, ট্রানজেকশন আইডি ও অ্যাডমিনের পাঠানো রিসিট ছবি দেখতে ও কপি করতে পারবেন।', 'Get instant notifications even offline. Tap any transaction in History to view full details, TrxID, and receipt photos attached by Admin.'),
      },
    ];

    final cur = slides[_page];
    final col = cur['color'] as Color;
    final isLast = _page == slides.length - 1;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(widget.state.t('অ্যাপ ব্যবহারের নিয়ম (${_page + 1}/${slides.length})', 'App Guide (${_page + 1}/${slides.length})'), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Colors.grey.shade500)),
                TextButton(onPressed: () => Navigator.pop(context), child: Text(widget.state.t('বাদ দিন', 'Skip'))),
              ],
            ),
            const SizedBox(height: 8),
            Container(padding: const EdgeInsets.all(20), decoration: BoxDecoration(color: col.withAlpha(32), shape: BoxShape.circle), child: Icon(cur['icon'] as IconData, color: col, size: 52)),
            const SizedBox(height: 18),
            Text(cur['title'] as String, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18.5, fontWeight: FontWeight.w900)),
            const SizedBox(height: 10),
            Text(cur['body'] as String, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, height: 1.55)),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(slides.length, (i) => Container(margin: const EdgeInsets.symmetric(horizontal: 4), width: _page == i ? 22 : 8, height: 8, decoration: BoxDecoration(color: _page == i ? col : Colors.grey.withAlpha(80), borderRadius: BorderRadius.circular(8)))),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                if (_page > 0) Expanded(child: OutlinedButton(onPressed: () => setState(() => _page--), child: Text(widget.state.t('আগেরটি', 'Back')))),
                if (_page > 0) const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: col, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 13), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                    onPressed: () => isLast ? Navigator.pop(context) : setState(() => _page++),
                    child: Text(isLast ? widget.state.t('শুরু করুন 🚀', 'Get Started 🚀') : widget.state.t('পরবর্তী →', 'Next →'), style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
