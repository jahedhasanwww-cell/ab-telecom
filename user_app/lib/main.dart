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

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: widget.state.appName,
      debugShowCheckedModeBanner: false,
      themeMode: widget.state.themeMode,
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: AppColors.primaryBlue, scaffoldBackgroundColor: AppColors.surfaceLight),
      darkTheme: ThemeData(useMaterial3: true, brightness: Brightness.dark, colorSchemeSeed: AppColors.primaryBlue, scaffoldBackgroundColor: AppColors.surfaceDark),
      home: _showSplash
          ? SplashScreen(state: widget.state, onComplete: () => setState(() => _showSplash = false))
          : _loggedIn
              ? HomeShell(api: widget.api, state: widget.state, onLogout: () => setState(() => _loggedIn = false))
              : LoginScreen(api: widget.api, state: widget.state, onLoggedIn: () => setState(() => _loggedIn = true)),
    );
  }
}
