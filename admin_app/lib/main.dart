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
    // If auto-lock is Off (0), resume directly into dashboard when already logged in!
    _pinUnlocked = _loggedIn && widget.state.autoLockMinutes == 0;
    widget.state.addListener(() {
      if (mounted) setState(() {});
    });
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

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AB Telecom Admin',
      debugShowCheckedModeBanner: false,
      themeMode: widget.state.themeMode,
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: AdminColors.indigo, scaffoldBackgroundColor: AdminColors.surfaceLight),
      darkTheme: ThemeData(useMaterial3: true, brightness: Brightness.dark, colorSchemeSeed: AdminColors.indigo, scaffoldBackgroundColor: AdminColors.surfaceDark),
      home: _showSplash
          ? AdminSplashScreen(onDone: () => setState(() => _showSplash = false))
          : !_loggedIn
              ? AdminLoginScreen(
                  api: widget.api,
                  state: widget.state,
                  onPasswordVerified: () => setState(() {
                    _loggedIn = true;
                    _pinUnlocked = false;
                  }),
                )
              : !_pinUnlocked
                  ? AdminPinLockScreen(
                      api: widget.api,
                      state: widget.state,
                      onUnlocked: () => setState(() => _pinUnlocked = true),
                      onForceLogout: () => setState(() {
                        _loggedIn = false;
                        _pinUnlocked = false;
                      }),
                    )
                  : AdminShell(
                      api: widget.api,
                      state: widget.state,
                      onLogout: () => setState(() {
                        _loggedIn = false;
                        _pinUnlocked = false;
                      }),
                      onManualLock: () => setState(() => _pinUnlocked = false),
                    ),
    );
  }
}
