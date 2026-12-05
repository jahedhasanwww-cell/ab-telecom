import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'theme/app_theme.dart';
import 'services/admin_api_service.dart';
import 'screens/admin_login_screen.dart';
import 'screens/admin_shell_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await EasyLocalization.ensureInitialized();

  runApp(
    EasyLocalization(
      supportedLocales: const [Locale('bn'), Locale('en')],
      path: 'assets/translations',
      fallbackLocale: const Locale('bn'),
      startLocale: const Locale('bn'),
      child: const ABTelecomAdminApp(),
    ),
  );
}

class ABTelecomAdminApp extends StatefulWidget {
  const ABTelecomAdminApp({super.key});

  @override
  State<ABTelecomAdminApp> createState() => _ABTelecomAdminAppState();
}

class _ABTelecomAdminAppState extends State<ABTelecomAdminApp> {
  final AdminApiService _api = AdminApiService();
  ThemeMode _themeMode = ThemeMode.light;
  bool _ready = false;
  bool _loggedIn = false;

  @override
  void initState() {
    super.initState();
    _api.hasSession().then((v) {
      if (mounted) setState(() { _loggedIn = v; _ready = true; });
    });
  }

  void _toggleTheme() {
    setState(() {
      _themeMode = _themeMode == ThemeMode.light ? ThemeMode.dark : ThemeMode.light;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'AB Telecom Admin',
      localizationsDelegates: context.localizationDelegates,
      supportedLocales: context.supportedLocales,
      locale: context.locale,
      theme: AdminTheme.light(context.locale),
      darkTheme: AdminTheme.dark(context.locale),
      themeMode: _themeMode,
      home: !_ready
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : _loggedIn
              ? AdminShellScreen(api: _api, onToggleTheme: _toggleTheme)
              : AdminLoginScreen(api: _api, onToggleTheme: _toggleTheme),
    );
  }
}
