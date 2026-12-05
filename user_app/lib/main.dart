import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'theme/app_theme.dart';
import 'services/api_service.dart';
import 'services/security_service.dart';
import 'services/fcm_service.dart';
import 'screens/login_screen.dart';
import 'screens/home_screen.dart';
import 'screens/pin_lock_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await EasyLocalization.ensureInitialized();

  runApp(
    EasyLocalization(
      supportedLocales: const [Locale('bn'), Locale('en')],
      path: 'assets/translations',
      fallbackLocale: const Locale('bn'),
      startLocale: const Locale('bn'),
      child: const ABTelecomUserApp(),
    ),
  );
}

class ABTelecomUserApp extends StatefulWidget {
  const ABTelecomUserApp({super.key});

  @override
  State<ABTelecomUserApp> createState() => _ABTelecomUserAppState();
}

class _ABTelecomUserAppState extends State<ABTelecomUserApp> {
  final ApiService _api = ApiService();
  final SecurityService _security = SecurityService();
  ThemeMode _themeMode = ThemeMode.light;
  bool _ready = false;
  bool _loggedIn = false;
  bool _locked = false;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    final active = await _api.hasSession();
    bool needsLock = false;
    if (active) {
      await FcmService.initializeAndSyncToken(_api);
      final hasPin = await _security.hasPin();
      final bioEnabled = await _security.isBiometricEnabled();
      needsLock = hasPin || bioEnabled;
    }
    if (mounted) {
      setState(() {
        _loggedIn = active;
        _locked = needsLock;
        _ready = true;
      });
    }
  }

  void _toggleTheme() {
    setState(() {
      _themeMode = _themeMode == ThemeMode.light ? ThemeMode.dark : ThemeMode.light;
    });
  }

  @override
  Widget build(BuildContext context) {
    Widget homeWidget;
    if (!_ready) {
      homeWidget = const Scaffold(body: Center(child: CircularProgressIndicator()));
    } else if (!_loggedIn) {
      homeWidget = LoginScreen(api: _api, onToggleTheme: _toggleTheme);
    } else if (_locked) {
      homeWidget = PinLockScreen(onUnlocked: () => setState(() => _locked = false));
    } else {
      homeWidget = HomeScreen(api: _api, onToggleTheme: _toggleTheme);
    }

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'AB Telecom',
      localizationsDelegates: context.localizationDelegates,
      supportedLocales: context.supportedLocales,
      locale: context.locale,
      theme: AppTheme.lightTheme(context.locale),
      darkTheme: AppTheme.darkTheme(context.locale),
      themeMode: _themeMode,
      home: homeWidget,
    );
  }
}
