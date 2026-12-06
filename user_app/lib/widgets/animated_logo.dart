import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/app_state.dart';

class AnimatedUserLogo extends StatefulWidget {
  final double size;
  final bool showFullLogo;
  final bool continuousShimmer;

  const AnimatedUserLogo({
    super.key,
    this.size = 110,
    this.showFullLogo = false,
    this.continuousShimmer = true,
  });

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
                      child: Image.asset(
                        widget.showFullLogo ? 'assets/images/user_logo.png' : 'assets/images/app_icon.png',
                        fit: BoxFit.contain,
                      ),
                    ),
                    Positioned.fill(
                      child: FractionalTranslation(
                        translation: Offset(-1.5 + 3.0 * _shimmerCtrl.value, 0),
                        child: Container(
                          width: widget.size * 0.45,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [Colors.white.withAlpha(0), Colors.white.withAlpha(90), Colors.white.withAlpha(0)],
                            ),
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
  final VoidCallback onComplete;
  const SplashScreen({super.key, required this.onComplete});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 2200), () {
      if (mounted) widget.onComplete();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF0A2463), Color(0xFF0E49B5), Color(0xFF0EA66C)],
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const AnimatedUserLogo(size: 165, showFullLogo: true),
            const SizedBox(height: 28),
            const Text('AB TELECOM', style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: 2.2)),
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
