import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/admin_state.dart';

class AnimatedAdminLogo extends StatefulWidget {
  final double size;
  const AnimatedAdminLogo({super.key, this.size = 120});

  @override
  State<AnimatedAdminLogo> createState() => _AnimatedAdminLogoState();
}

class _AnimatedAdminLogoState extends State<AnimatedAdminLogo> with TickerProviderStateMixin {
  late final AnimationController _entry;
  late final AnimationController _glow;

  @override
  void initState() {
    super.initState();
    _entry = AnimationController(vsync: this, duration: const Duration(milliseconds: 950))..forward();
    _glow = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))..repeat();
  }

  @override
  void dispose() {
    _entry.dispose();
    _glow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scale = CurvedAnimation(parent: _entry, curve: Curves.easeOutBack);
    return AnimatedBuilder(
      animation: Listenable.merge([_entry, _glow]),
      builder: (_, __) {
        final wave = (math.sin(_glow.value * 2 * math.pi) + 1) / 2;
        return Transform.scale(
          scale: scale.value * (1.0 + 0.025 * wave),
          child: Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: Color.lerp(AdminColors.indigo, AdminColors.gold, wave)!, width: 2.5),
              boxShadow: [
                BoxShadow(color: AdminColors.indigo.withAlpha(90), blurRadius: 24, spreadRadius: 2),
                BoxShadow(color: AdminColors.gold.withAlpha((40 + 50 * wave).toInt()), blurRadius: 18),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(25),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.asset('assets/images/admin_logo.png', fit: BoxFit.cover),
                  Positioned.fill(
                    child: FractionalTranslation(
                      translation: Offset(-1.5 + 3.0 * _glow.value, 0),
                      child: Container(
                        width: widget.size * 0.4,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Colors.transparent, AdminColors.gold.withAlpha(85), Colors.transparent],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class AdminSplashScreen extends StatefulWidget {
  final VoidCallback onDone;
  const AdminSplashScreen({super.key, required this.onDone});

  @override
  State<AdminSplashScreen> createState() => _AdminSplashScreenState();
}

class _AdminSplashScreenState extends State<AdminSplashScreen> {
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 2200), () {
      if (mounted) widget.onDone();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF0A2E8A), AdminColors.brightBlue, Color(0xFF0096D6)]),
        ),
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedAdminLogo(size: 165),
            SizedBox(height: 24),
            Text('AB TELECOM', style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: 2.2)),
            SizedBox(height: 4),
            Text('EXECUTIVE ADMIN PANEL', style: TextStyle(color: AdminColors.gold, fontSize: 13.5, fontWeight: FontWeight.w800, letterSpacing: 3.0)),
            SizedBox(height: 36),
            SizedBox(width: 26, height: 26, child: CircularProgressIndicator(color: AdminColors.gold, strokeWidth: 2.5)),
          ],
        ),
      ),
    );
  }
}
