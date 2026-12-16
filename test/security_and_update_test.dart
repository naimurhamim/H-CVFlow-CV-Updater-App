import 'dart:io';

import 'package:cv_writer/models/cv_document.dart';
import 'package:cv_writer/models/security_settings.dart';
import 'package:cv_writer/providers/cv_workspace_provider.dart';
import 'package:cv_writer/services/auth_service.dart';
import 'package:cv_writer/services/cv_pdf_service.dart';
import 'package:cv_writer/services/local_storage_service.dart';
import 'package:cv_writer/services/update_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    CvPdfService.preloadFontsFromBytes(
      regular: File('assets/fonts/roboto-regular.ttf').readAsBytesSync(),
      bold: File('assets/fonts/roboto-bold.ttf').readAsBytesSync(),
      italic: File('assets/fonts/roboto-italic.ttf').readAsBytesSync(),
      boldItalic: File('assets/fonts/roboto-bolditalic.ttf').readAsBytesSync(),
    );
  });

  test('Starter workspace is clean and free of personal data', () {
    final ws = CvWorkspace.starter();
    final dumped = ws.toJsonString().toLowerCase();

    expect(ws.isStarterPristine, isTrue);
    expect(ws.master.header.name, 'ALEX MORGAN');
    expect(dumped, contains('alex.morgan@example.com'));
    expect(dumped, isNot(contains('@gmail.com')));
    expect(dumped, isNot(contains('+880')));
  });

  test('wipeForSignOut deletes workspace files and restores pristine starter',
      () async {
    final tempRoot = await Directory.systemTemp.createTemp('h_cvflow_test_');
    addTearDown(() async {
      if (await tempRoot.exists()) {
        await tempRoot.delete(recursive: true);
      }
    });

    final storage = LocalStorageService(baseDirOverride: tempRoot);
    final wsProv = CvWorkspaceProvider(storage: storage);
    addTearDown(wsProv.dispose);
    await wsProv.init();

    wsProv.updateHeader(
      wsProv.master.header.copyWith(name: 'CUSTOM USER'),
    );
    expect(wsProv.workspace.isStarterPristine, isFalse);
    await wsProv.flushSave();

    final savedFile = File('${tempRoot.path}${Platform.pathSeparator}cv_writer${Platform.pathSeparator}workspace.json');
    expect(await savedFile.exists(), isTrue);

    await wsProv.wipeForSignOut();
    expect(await savedFile.exists(), isFalse);
    expect(wsProv.master.header.name, 'ALEX MORGAN');
    expect(wsProv.workspace.isStarterPristine, isTrue);
  });

  test('AuthService hashes PIN, locks after 5 bad tries, recovers, and wipes',
      () async {
    SharedPreferences.setMockInitialValues({});
    final auth = AuthService();
    await auth.init();

    expect(auth.hasConfiguredPin, isFalse);
    await auth.setPin(
      '2580',
      recoveryQuestion: 'Birth city?',
      recoveryAnswer: 'Dhaka',
    );
    expect(auth.hasConfiguredPin, isTrue);
    expect(auth.verifyRecoveryAnswer('  dhaka '), isTrue);

    expect(await auth.verifyPin('2580'), isTrue);
    auth.lock();
    expect(auth.isAuthenticated, isFalse);

    for (var i = 0; i < AuthService.maxFailedAttempts; i++) {
      expect(await auth.verifyPin('9999'), isFalse);
    }
    expect(auth.isLockedOut, isTrue);

    final exported = auth.exportSecuritySettings()!;
    expect(exported.pinHash, isNot('2580'));

    final newerCloud = exported.copyWith(
      pinEnabled: false,
      updatedAt: DateTime.now().toUtc().add(const Duration(minutes: 2)),
    );
    final resolved = SecuritySettings.resolve(cloud: newerCloud, local: exported);
    expect(resolved?.pinEnabled, isFalse);

    await auth.clearAllOnSignOut();
    expect(auth.hasConfiguredPin, isFalse);
    expect(auth.isAuthenticated, isTrue);
  });

  test('UpdateService compares versions and picks platform assets accurately',
      () {
    expect(UpdateService.isVersionNewer('2.0.0', 'v2.0.1'), isTrue);
    expect(UpdateService.isVersionNewer('2.0.0+1', '2.1.0'), isTrue);
    expect(UpdateService.isVersionNewer('2.1.0', 'v2.0.9'), isFalse);
    expect(UpdateService.isVersionNewer('2.0.0', '2.0.0'), isFalse);

    final assets = [
      {
        'name': 'H-CVFlow-arm64-v8a.apk',
        'browser_download_url': 'https://example.com/H-CVFlow-arm64-v8a.apk',
      },
      {
        'name': 'H-CVFlow-universal.apk',
        'browser_download_url': 'https://example.com/H-CVFlow-universal.apk',
      },
      {
        'name': 'H-CVFlow-windows-setup.exe',
        'browser_download_url':
            'https://example.com/H-CVFlow-windows-setup.exe',
      },
    ];

    expect(
      UpdateService.selectPreferredAssetUrl(
        assets,
        fallbackUrl: 'https://example.com',
        isWindows: false,
        supportedAbis: const ['arm64-v8a'],
      ),
      'https://example.com/H-CVFlow-arm64-v8a.apk',
    );
    expect(
      UpdateService.selectPreferredAssetUrl(
        assets,
        fallbackUrl: 'https://example.com',
        isWindows: true,
      ),
      'https://example.com/H-CVFlow-windows-setup.exe',
    );
  });
}
