import 'dart:io';

import 'package:cv_writer/app.dart';
import 'package:cv_writer/models/cv_document.dart';
import 'package:cv_writer/providers/cloud_sync_provider.dart';
import 'package:cv_writer/providers/cv_workspace_provider.dart';
import 'package:cv_writer/providers/theme_provider.dart';
import 'package:cv_writer/providers/update_provider.dart';
import 'package:cv_writer/services/auth_service.dart';
import 'package:cv_writer/services/cloud_sync_service.dart';
import 'package:cv_writer/services/cv_pdf_service.dart';
import 'package:cv_writer/services/local_storage_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _InMemoryLocalStorage extends LocalStorageService {
  CvWorkspace? _ws;

  @override
  Future<({CvWorkspace workspace, bool importedFromLegacy})> loadWorkspace() async {
    _ws ??= CvWorkspace.starter();
    return (workspace: _ws!, importedFromLegacy: false);
  }

  @override
  Future<void> saveWorkspace(CvWorkspace workspace) async {
    _ws = workspace;
  }

  @override
  Future<void> clearAllLocalData() async {
    _ws = null;
  }
}

Future<({CvWriterApp app, CvWorkspaceProvider ws, CloudSyncProvider sync, AuthService auth})>
    _createTestApp({
  ThemeMode mode = ThemeMode.light,
}) async {
  SharedPreferences.setMockInitialValues({
    'cv_writer_theme_mode': mode.name,
  });
  final themeProvider = ThemeProvider();
  await themeProvider.init();

  final authService = AuthService();
  await authService.init();

  final workspaceProvider = CvWorkspaceProvider(storage: _InMemoryLocalStorage());
  await workspaceProvider.init();

  final cloudSyncProvider = CloudSyncProvider(
    syncService: CloudSyncService.disabled(),
    workspaceProvider: workspaceProvider,
    authService: authService,
  );
  await cloudSyncProvider.init();

  return (
    app: CvWriterApp(
      themeProvider: themeProvider,
      authService: authService,
      workspaceProvider: workspaceProvider,
      cloudSyncProvider: cloudSyncProvider,
      updateProvider: UpdateProvider.disabled(),
    ),
    ws: workspaceProvider,
    sync: cloudSyncProvider,
    auth: authService,
  );
}

void main() {
  setUpAll(() {
    CvPdfService.preloadFontsFromBytes(
      regular: File('assets/fonts/roboto-regular.ttf').readAsBytesSync(),
      bold: File('assets/fonts/roboto-bold.ttf').readAsBytesSync(),
      italic: File('assets/fonts/roboto-italic.ttf').readAsBytesSync(),
      boldItalic: File('assets/fonts/roboto-bolditalic.ttf').readAsBytesSync(),
    );
    CvPdfService.preloadSerifFontsFromBytes(
      regular: File('assets/fonts/ptserif-regular.ttf').readAsBytesSync(),
      bold: File('assets/fonts/ptserif-bold.ttf').readAsBytesSync(),
      italic: File('assets/fonts/ptserif-italic.ttf').readAsBytesSync(),
      boldItalic: File('assets/fonts/ptserif-bolditalic.ttf').readAsBytesSync(),
    );
  });

  testWidgets('Desktop Split-Pane renders cleanly in Light & Dark monochrome',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final created = await _createTestApp(mode: ThemeMode.light);
    addTearDown(created.ws.dispose);
    addTearDown(created.sync.dispose);

    await tester.pumpWidget(created.app);
    await tester.pumpAndSettle();

    expect(find.text('H-CVFlow'), findsOneWidget);
    expect(find.text('Master (All)'), findsOneWidget);
    expect(find.text('CV1 · Modern'), findsOneWidget);

    // Open blurred 2x2 Template Picker and switch to CV3 Ivy ATS
    await tester.tap(find.text('CV1 · Modern'));
    await tester.pumpAndSettle();
    expect(find.text('Modern ATS'), findsOneWidget);
    expect(find.text('Classic Photo'), findsOneWidget);
    expect(find.text('Ivy / Jake ATS'), findsOneWidget);
    expect(find.text('Executive Minimal'), findsOneWidget);

    await tester.tap(find.text('Ivy / Jake ATS'));
    await tester.pumpAndSettle();
    expect(created.ws.activeLayout, CvLayoutStyle.cv3IvyAts);
    expect(find.text('CV3 · Ivy ATS'), findsOneWidget);

    // Switch Role View via compact dropdown pill
    await tester.tap(find.text('Master (All)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('AI & ML'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    // Open Quick Search via tooltip button
    await tester.tap(find.byTooltip('Quick Search (Ctrl+K)'));
    await tester.pumpAndSettle();
    expect(
      find.text('Search projects, skills, certs, education...'),
      findsOneWidget,
    );
    expect(find.textContaining('PulseTrack'), findsWidgets);
  });

  testWidgets('Mobile Floating Pill Dock navigates cleanly in Dark OLED mode',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final created = await _createTestApp(mode: ThemeMode.dark);
    addTearDown(created.ws.dispose);
    addTearDown(created.sync.dispose);

    await tester.pumpWidget(created.app);
    await tester.pumpAndSettle();

    expect(find.text('Header & Contact'), findsOneWidget);
    expect(find.text('Google Drive Sync'), findsOneWidget);
    expect(find.text('Hub'), findsOneWidget);
    expect(find.text('Editor'), findsOneWidget);
    expect(find.text('Preview'), findsOneWidget);

    await tester.tap(find.text('Editor'));
    await tester.pumpAndSettle();
    expect(find.text('CV Editor'), findsOneWidget);

    await tester.tap(find.text('Preview'));
    await tester.pumpAndSettle();
    expect(find.text('CV1 · Modern'), findsOneWidget);
  });
}
