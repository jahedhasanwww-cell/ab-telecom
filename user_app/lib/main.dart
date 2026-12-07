import 'package:flutter/material.dart';
import 'core/api_service.dart';
import 'core/app_state.dart';
import 'widgets/animated_logo.dart';
import 'screens/login_screen.dart';
import 'screens/home_shell.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final api = ApiService();
  final state = AppState();
  await api.init();
  await state.loadPrefs();
  runApp(AbTelecomUserApp(api: api, state: state));
}

class AbTelecomUserApp extends StatefulWidget {
  final ApiService api;
  final AppState state;
  const AbTelecomUserApp({super.key, required this.api, required this.state});

  @override
  State<AbTelecomUserApp> createState() => _AbTelecomUserAppState();
}

class _AbTelecomUserAppState extends State<AbTelecomUserApp> {
  bool _showSplash = true;
  bool _loggedIn = false;

  @override
  void initState() {
    super.initState();
    _loggedIn = widget.api.isLoggedIn;
    widget.state.addListener(() { if (mounted) setState(() {}); });
  }

  ThemeData _buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorSchemeSeed: AppColors.primaryBlue,
      scaffoldBackgroundColor: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
      appBarTheme: const AppBarTheme(
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white),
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
        color: isDark ? AppColors.cardDark : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: isDark ? Colors.white.withAlpha(35) : const Color(0xFFDCE5F2)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? const Color(0xFF152542) : Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: isDark ? Colors.white.withAlpha(45) : const Color(0xFFCBD5E1)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.primaryBlue, width: 1.8),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: widget.state.appName,
      debugShowCheckedModeBanner: false,
      themeMode: widget.state.themeMode,
      theme: _buildTheme(Brightness.light),
      darkTheme: _buildTheme(Brightness.dark),
      home: _showSplash
          ? SplashScreen(state: widget.state, onComplete: () => setState(() => _showSplash = false))
          : _loggedIn
              ? HomeShell(api: widget.api, state: widget.state, onLogout: () => setState(() => _loggedIn = false))
              : LoginScreen(api: widget.api, state: widget.state, onLoggedIn: () => setState(() => _loggedIn = true)),
    );
  }
}
