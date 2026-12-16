import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'providers/cloud_sync_provider.dart';
import 'providers/cv_workspace_provider.dart';
import 'providers/theme_provider.dart';
import 'providers/update_provider.dart';
import 'screens/home_shell.dart';
import 'screens/lock_screen.dart';
import 'services/auth_service.dart';
import 'theme/app_theme.dart';

/// Root H-CVFlow Flutter application configured in strict Black & White monochrome
/// with PIN/biometric app lock gate and slide page transitions.
class CvWriterApp extends StatefulWidget {
  const CvWriterApp({
    super.key,
    required this.themeProvider,
    required this.authService,
    required this.workspaceProvider,
    required this.cloudSyncProvider,
    required this.updateProvider,
  });

  final ThemeProvider themeProvider;
  final AuthService authService;
  final CvWorkspaceProvider workspaceProvider;
  final CloudSyncProvider cloudSyncProvider;
  final UpdateProvider updateProvider;

  @override
  State<CvWriterApp> createState() => _CvWriterAppState();
}

class _CvWriterAppState extends State<CvWriterApp> with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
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
    } else if (state == AppLifecycleState.resumed) {
      final pausedAt = _pausedAt;
      _pausedAt = null;
      final auth = widget.authService;
      if (auth.consumeAutoLockSuppression()) return;
      if (pausedAt != null &&
          DateTime.now().difference(pausedAt) >= const Duration(seconds: 5) &&
          auth.authEnabled &&
          auth.isAuthenticated &&
          !auth.isBiometricInProgress) {
        _navKey.currentState?.popUntil((route) => route.isFirst);
        auth.lock();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>.value(
          value: widget.themeProvider,
        ),
        ChangeNotifierProvider<AuthService>.value(
          value: widget.authService,
        ),
        ChangeNotifierProvider<CvWorkspaceProvider>.value(
          value: widget.workspaceProvider,
        ),
        ChangeNotifierProvider<CloudSyncProvider>.value(
          value: widget.cloudSyncProvider,
        ),
        ChangeNotifierProvider<UpdateProvider>.value(
          value: widget.updateProvider,
        ),
      ],
      child: Consumer2<ThemeProvider, AuthService>(
        builder: (context, theme, auth, _) {
          return MaterialApp(
            navigatorKey: _navKey,
            title: 'H-CVFlow',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            themeMode: theme.themeMode,
            home: auth.authEnabled && !auth.isAuthenticated
                ? LockScreen(onAuthenticated: auth.unlock)
                : const HomeShell(),
          );
        },
      ),
    );
  }
}
