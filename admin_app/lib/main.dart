import 'package:flutter/material.dart';
import 'core/admin_api.dart';
import 'core/admin_state.dart';
import 'widgets/animated_admin_logo.dart';
import 'screens/admin_login_pin_screens.dart';
import 'screens/admin_shell.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final api = AdminApi();
  final state = AdminState();
  await api.init();
  await state.loadPrefs();
  runApp(AbTelecomAdminApp(api: api, state: state));
}

class AbTelecomAdminApp extends StatefulWidget {
  final AdminApi api;
  final AdminState state;
  const AbTelecomAdminApp({super.key, required this.api, required this.state});

  @override
  State<AbTelecomAdminApp> createState() => _AbTelecomAdminAppState();
}

class _AbTelecomAdminAppState extends State<AbTelecomAdminApp> with WidgetsBindingObserver {
  bool _showSplash = true;
  bool _loggedIn = false;
  bool _pinUnlocked = false;
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loggedIn = widget.api.isLoggedIn;
    _pinUnlocked = _loggedIn && widget.state.autoLockMinutes == 0;
    widget.state.addListener(() { if (mounted) setState(() {}); });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _pausedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed && _loggedIn && _pinUnlocked) {
      final mins = widget.state.autoLockMinutes;
      if (mins > 0 && _pausedAt != null && DateTime.now().difference(_pausedAt!).inMinutes >= mins) {
        setState(() => _pinUnlocked = false);
      }
    }
  }

  ThemeData _buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorSchemeSeed: AdminColors.brightBlue,
      scaffoldBackgroundColor: isDark ? AdminColors.surfaceDark : AdminColors.surfaceLight,
      appBarTheme: const AppBarTheme(
        elevation: 0,
        titleTextStyle: TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800, color: Colors.white),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      cardTheme: CardThemeData(
        elevation: isDark ? 0 : 2,
        color: isDark ? AdminColors.cardDark : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: isDark ? Colors.white.withAlpha(35) : const Color(0xFFDCE5F2)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? const Color(0xFF152645) : Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: isDark ? Colors.white.withAlpha(45) : const Color(0xFFCBD5E1)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AdminColors.brightBlue, width: 1.8),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AB Telecom Admin',
      debugShowCheckedModeBanner: false,
      themeMode: widget.state.themeMode,
      theme: _buildTheme(Brightness.light),
      darkTheme: _buildTheme(Brightness.dark),
      home: _showSplash
          ? AdminSplashScreen(onDone: () => setState(() => _showSplash = false))
          : !_loggedIn
              ? AdminLoginScreen(api: widget.api, state: widget.state, onPasswordVerified: () => setState(() { _loggedIn = true; _pinUnlocked = false; }))
              : !_pinUnlocked
                  ? AdminPinLockScreen(api: widget.api, state: widget.state, onUnlocked: () => setState(() => _pinUnlocked = true), onForceLogout: () => setState(() { _loggedIn = false; _pinUnlocked = false; }))
                  : AdminShell(api: widget.api, state: widget.state, onLogout: () => setState(() { _loggedIn = false; _pinUnlocked = false; }), onManualLock: () => setState(() => _pinUnlocked = false)),
    );
  }
}
