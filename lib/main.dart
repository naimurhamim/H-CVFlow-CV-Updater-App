import 'dart:async';

import 'package:flutter/material.dart';

import 'app.dart';
import 'providers/cloud_sync_provider.dart';
import 'providers/cv_workspace_provider.dart';
import 'providers/theme_provider.dart';
import 'providers/update_provider.dart';
import 'services/auth_service.dart';
import 'services/cloud_sync_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final themeProvider = ThemeProvider();
  final authService = AuthService();
  final workspaceProvider = CvWorkspaceProvider();
  final cloudSyncProvider = CloudSyncProvider(
    syncService: CloudSyncService(),
    workspaceProvider: workspaceProvider,
    authService: authService,
  );
  final updateProvider = UpdateProvider();

  await themeProvider.init();
  await authService.init();
  await workspaceProvider.init();
  unawaited(cloudSyncProvider.init());

  runApp(
    CvWriterApp(
      themeProvider: themeProvider,
      authService: authService,
      workspaceProvider: workspaceProvider,
      cloudSyncProvider: cloudSyncProvider,
      updateProvider: updateProvider,
    ),
  );
}
