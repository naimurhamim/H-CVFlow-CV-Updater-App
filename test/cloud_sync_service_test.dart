import 'package:cv_writer/services/cloud_sync_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('CloudSyncService uses built-in Web Client ID and honors overrides',
      () async {
    SharedPreferences.setMockInitialValues({});
    final service = CloudSyncService();
    await service.loadConfig();

    expect(
      service.effectiveWebClientId,
      CloudSyncService.defaultWebServerClientId,
    );
    expect(service.effectiveDesktopClientId, isEmpty);

    await service.saveOAuthConfig(
      webClientId: 'custom-web-id',
      desktopClientId: 'custom-desktop-id',
    );
    expect(service.effectiveWebClientId, 'custom-web-id');
    expect(service.effectiveDesktopClientId, 'custom-desktop-id');

    final reloaded = CloudSyncService();
    await reloaded.loadConfig();
    expect(reloaded.effectiveWebClientId, 'custom-web-id');
    expect(reloaded.effectiveDesktopClientId, 'custom-desktop-id');

    await reloaded.saveOAuthConfig(webClientId: '');
    expect(
      reloaded.effectiveWebClientId,
      CloudSyncService.defaultWebServerClientId,
    );
  });
}
