import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../providers/cloud_sync_provider.dart';
import '../providers/cv_workspace_provider.dart';
import '../providers/theme_provider.dart';
import '../providers/update_provider.dart';
import '../services/auth_service.dart';
import '../services/update_service.dart';
import '../theme/mono_tokens.dart';
import '../widgets/app_animations.dart';
import '../widgets/app_toast.dart';
import '../widgets/cloud_sync_dialog.dart';
import '../widgets/mono_surface.dart';
import '../widgets/receipt_form_widgets.dart';
import '../widgets/signature_pad_dialog.dart';
import 'pin_setup_screen.dart';

/// Monochrome Settings & Data Management screen.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _importJson(
    BuildContext context,
    CvWorkspaceProvider ws, {
    required bool legacyMode,
  }) async {
    Provider.of<AuthService?>(context, listen: false)?.suppressNextAutoLock();
    final res = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['json'],
      withData: true,
    );
    final picked = res?.files.firstOrNull;
    if (picked == null) return;
    try {
      String raw;
      Directory? assetsDir;
      if (picked.path != null && picked.path!.isNotEmpty) {
        final f = File(picked.path!);
        raw = await f.readAsString();
        final candidateAssets = Directory(p.join(f.parent.path, 'assets'));
        if (await candidateAssets.exists()) assetsDir = candidateAssets;
      } else if (picked.bytes != null) {
        raw = String.fromCharCodes(picked.bytes!);
      } else {
        return;
      }
      if (legacyMode) {
        await ws.importLegacyJson(raw, assetsDir: assetsDir);
      } else {
        await ws.importWorkspaceJson(raw);
      }
      if (context.mounted) {
        showAppToast(context, 'Imported CV data', type: AppToastType.success);
      }
    } catch (e) {
      if (context.mounted) {
        showAppToast(context, 'Import failed: $e', type: AppToastType.error);
      }
    }
  }

  Future<void> _exportBackupJson(
    BuildContext context,
    CvWorkspaceProvider ws,
  ) async {
    try {
      final tmp = await getTemporaryDirectory();
      final out = File(p.join(tmp.path, 'h_cvflow_backup.json'));
      await out.writeAsString(ws.workspace.toJsonString());
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(out.path)],
          text: 'H-CVFlow backup JSON',
        ),
      );
    } catch (e) {
      if (context.mounted) {
        showAppToast(context, 'Backup export failed: $e',
            type: AppToastType.error);
      }
    }
  }

  Future<void> _pickImage(
    BuildContext context,
    CvWorkspaceProvider ws, {
    required bool isProfile,
  }) async {
    Provider.of<AuthService?>(context, listen: false)?.suppressNextAutoLock();
    final res = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['png', 'jpg', 'jpeg', 'webp'],
      withData: true,
    );
    final file = res?.files.firstOrNull;
    if (file?.bytes == null) return;
    if (isProfile) {
      ws.setProfileImage(file!.bytes!, filename: file.name);
    } else {
      ws.setSignatureImage(file!.bytes!, filename: file.name);
    }
    if (context.mounted) {
      showAppToast(
        context,
        isProfile ? 'Profile photo updated' : 'Signature image updated',
        type: AppToastType.success,
      );
    }
  }

  Future<void> _confirmReset(
    BuildContext context,
    CvWorkspaceProvider ws,
  ) async {
    final ok = await showAppAnimatedDialog<bool>(
      context: context,
      builder: (ctx) {
        final m = ctx.mono;
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Material(
              color: Colors.transparent,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: MonoSurface(
                  borderRadius: AppRadius.lg,
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Reset to Starter CV?',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'This replaces your local edits with the default starter CV.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: m.textSecondary),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.of(ctx).pop(false),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: m.textPrimary,
                                side: BorderSide(color: m.borderStrong),
                                shape: const StadiumBorder(),
                              ),
                              child: const Text('Cancel'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: () => Navigator.of(ctx).pop(true),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: m.primary,
                                foregroundColor: m.onPrimary,
                                elevation: 0,
                                shape: const StadiumBorder(),
                              ),
                              child: const Text('Reset'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );

    if (ok == true && context.mounted) {
      await ws.resetToStarter();
      if (context.mounted) {
        showAppToast(context, 'Reset to starter CV');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
    final themeProv = context.watch<ThemeProvider>();
    final ws = context.watch<CvWorkspaceProvider>();
    final sync = context.watch<CloudSyncProvider>();
    final auth = context.watch<AuthService?>();
    final upd = context.watch<UpdateProvider?>();
    final images = ws.master.images;
    final bottomPad = AppLayout.bottomSystemInset(context);

    return Scaffold(
      backgroundColor: m.bg,
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 660),
            child: Column(
              children: [
                const ReceiptHeaderBar(
                  title: 'Settings',
                  subtitle: 'Monochrome Theme · Cloud Sync · Assets',
                ),
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(16, 6, 16, 24 + bottomPad),
                    children: [
                      _SectionLabel('APPEARANCE (PURE BLACK & WHITE)', m),
                      const SizedBox(height: 8),
                      SlidingSegmentedPill(
                        items: const [
                          (label: 'System', icon: Icons.brightness_auto_outlined),
                          (label: 'Light', icon: Icons.light_mode_outlined),
                          (label: 'Dark', icon: Icons.dark_mode_outlined),
                        ],
                        selectedIndex: switch (themeProv.themeMode) {
                          ThemeMode.system => 0,
                          ThemeMode.light => 1,
                          ThemeMode.dark => 2,
                        },
                        onSelected: (i) {
                          themeProv.setThemeMode(
                            i == 0
                                ? ThemeMode.system
                                : i == 1
                                    ? ThemeMode.light
                                    : ThemeMode.dark,
                          );
                        },
                      ),
                      const SizedBox(height: 20),

                      _SectionLabel('OWN-GMAIL CLOUD SYNC', m),
                      const SizedBox(height: 8),
                      BouncyTap(
                        onTap: () => showCloudSyncDialog(context),
                        child: MonoSurface(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              const Icon(Icons.cloud_sync_outlined),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      sync.profile?.email ?? 'Not connected',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                    Text(
                                      'Private Google Drive appDataFolder (PC & Android)',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: m.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(Icons.chevron_right_rounded),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),

                      _SectionLabel('CV2 CLASSIC PHOTO & SIGNATURE', m),
                      const SizedBox(height: 8),
                      MonoSurface(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          children: [
                            _AssetRow(
                              title: 'Profile Photo',
                              hasAsset: images.profileBase64.isNotEmpty,
                              onPick: () =>
                                  _pickImage(context, ws, isProfile: true),
                              onClear: images.profileBase64.isEmpty
                                  ? null
                                  : () {
                                      ws.clearProfileImage();
                                      showAppToast(context, 'Photo removed');
                                    },
                            ),
                            Divider(height: 20, color: m.border),
                            _AssetRow(
                              title: 'Signature',
                              hasAsset: images.signatureBase64.isNotEmpty,
                              onPick: () =>
                                  _pickImage(context, ws, isProfile: false),
                              onDraw: () async {
                                final png =
                                    await showSignaturePadDialog(context);
                                if (png != null && context.mounted) {
                                  ws.setSignatureImage(png);
                                  showAppToast(
                                    context,
                                    'Signature updated',
                                    type: AppToastType.success,
                                  );
                                }
                              },
                              onClear: images.signatureBase64.isEmpty
                                  ? null
                                  : () {
                                      ws.clearSignatureImage();
                                      showAppToast(
                                          context, 'Signature removed');
                                    },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      _SectionLabel('BACKUP & LEGACY MIGRATION', m),
                      const SizedBox(height: 8),
                      MonoSurface(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        child: Column(
                          children: [
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.file_upload_outlined),
                              title: const Text(
                                'Import Legacy cv_data.json',
                                style: TextStyle(
                                    fontWeight: FontWeight.w600, fontSize: 13.5),
                              ),
                              subtitle: const Text(
                                'Loads old CV-Writer JSON + assets',
                                style: TextStyle(fontSize: 12),
                              ),
                              onTap: () =>
                                  _importJson(context, ws, legacyMode: true),
                            ),
                            Divider(height: 1, color: m.border),
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.backup_outlined),
                              title: const Text(
                                'Export Workspace Backup (.json)',
                                style: TextStyle(
                                    fontWeight: FontWeight.w600, fontSize: 13.5),
                              ),
                              onTap: () => _exportBackupJson(context, ws),
                            ),
                            Divider(height: 1, color: m.border),
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.restore_page_outlined),
                              title: const Text(
                                'Restore Workspace Backup (.json)',
                                style: TextStyle(
                                    fontWeight: FontWeight.w600, fontSize: 13.5),
                              ),
                              onTap: () =>
                                  _importJson(context, ws, legacyMode: false),
                            ),
                            Divider(height: 1, color: m.border),
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.restart_alt_rounded),
                              title: const Text(
                                'Reset to Starter CV',
                                style: TextStyle(
                                    fontWeight: FontWeight.w600, fontSize: 13.5),
                              ),
                              onTap: () => _confirmReset(context, ws),
                            ),
                          ],
                        ),
                      ),
                      if (auth != null) ...[
                        const SizedBox(height: 20),
                        _SectionLabel('SECURITY & APP LOCK', m),
                        const SizedBox(height: 8),
                        MonoSurface(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          child: Column(
                            children: [
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                secondary: const Icon(Icons.lock_outline_rounded),
                                title: const Text(
                                  'Passcode Lock',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13.5,
                                  ),
                                ),
                                subtitle: Text(
                                  auth.hasConfiguredPin
                                      ? 'Protected by 4-digit PIN (Drive synced)'
                                      : 'Protect CV workspace with a 4-digit PIN',
                                  style: const TextStyle(fontSize: 12),
                                ),
                                value: auth.hasConfiguredPin,
                                onChanged: (enable) {
                                  Navigator.of(context).push(
                                    SlidePageRoute<bool>(
                                      builder: (_) => PinSetupScreen(
                                        mode: enable
                                            ? PinSetupMode.create
                                            : PinSetupMode.verifyToDisable,
                                      ),
                                    ),
                                  );
                                },
                              ),
                              if (auth.hasConfiguredPin) ...[
                                Divider(height: 1, color: m.border),
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: const Icon(Icons.pin_outlined),
                                  title: const Text(
                                    'Change Passcode',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  onTap: () {
                                    Navigator.of(context).push(
                                      SlidePageRoute<bool>(
                                        builder: (_) => const PinSetupScreen(
                                          mode: PinSetupMode.change,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                                if (auth.hasBiometrics) ...[
                                  Divider(height: 1, color: m.border),
                                  SwitchListTile(
                                    contentPadding: EdgeInsets.zero,
                                    secondary:
                                        const Icon(Icons.fingerprint_rounded),
                                    title: const Text(
                                      'Biometric Unlock',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                    subtitle: const Text(
                                      'Fingerprint / Face unlock',
                                      style: TextStyle(fontSize: 12),
                                    ),
                                    value: auth.biometricEnabled,
                                    onChanged: (v) =>
                                        auth.setBiometricEnabled(v),
                                  ),
                                ],
                                Divider(height: 1, color: m.border),
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: const Icon(Icons.help_outline_rounded),
                                  title: const Text(
                                    'Recovery Question',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  subtitle: Text(
                                    auth.hasRecoveryQuestion
                                        ? 'Configured'
                                        : 'Set backup question in case you forget PIN',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  onTap: () {
                                    Navigator.of(context).push(
                                      SlidePageRoute<bool>(
                                        builder: (_) => const PinSetupScreen(
                                          mode: PinSetupMode.recoveryOnly,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                      if (upd != null && !kIsWeb) ...[
                        const SizedBox(height: 20),
                        _SectionLabel('UPDATES & SHOREBIRD OTA', m),
                        const SizedBox(height: 8),
                        MonoSurface(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          child: ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.system_update_outlined),
                            title: FutureBuilder<String>(
                              future: UpdateService.getCurrentVersion(),
                              builder: (_, snap) {
                                final ver = snap.data ?? '2.1.0';
                                return Text(
                                  'H-CVFlow v$ver · Check for Updates',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13.5,
                                  ),
                                );
                              },
                            ),
                            subtitle: Text(
                              upd.isChecking
                                  ? 'Checking GitHub Releases...'
                                  : 'Silent OTA patches enabled (Shorebird)',
                              style: const TextStyle(fontSize: 12),
                            ),
                            trailing: upd.isChecking
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2),
                                  )
                                : const Icon(Icons.chevron_right_rounded),
                            onTap: upd.isChecking
                                ? null
                                : () async {
                                    final res = await upd.checkManually();
                                    if (!context.mounted) return;
                                    if (res.update != null) {
                                      await UpdateService.showUpdateDialog(
                                        context,
                                        res.update!,
                                      );
                                    } else if (res.error != null) {
                                      showAppToast(
                                        context,
                                        res.error!,
                                        type: AppToastType.error,
                                      );
                                    } else {
                                      upd.markUpToDate();
                                      showAppToast(
                                        context,
                                        'You are on the latest version!',
                                        type: AppToastType.success,
                                      );
                                    }
                                  },
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text, this.m);
  final String text;
  final MonoTokens m;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.6,
        color: m.textSecondary,
      ),
    );
  }
}

class _AssetRow extends StatelessWidget {
  const _AssetRow({
    required this.title,
    required this.hasAsset,
    required this.onPick,
    this.onDraw,
    this.onClear,
  });

  final String title;
  final bool hasAsset;
  final VoidCallback onPick;
  final VoidCallback? onDraw;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13.5,
                ),
              ),
              Text(
                hasAsset ? 'Ready for CV2 Classic' : 'Not set',
                style: TextStyle(fontSize: 12, color: m.textSecondary),
              ),
            ],
          ),
        ),
        if (onDraw != null)
          TextButton(
            onPressed: onDraw,
            style: TextButton.styleFrom(foregroundColor: m.textPrimary),
            child: const Text('Draw'),
          ),
        TextButton(
          onPressed: onPick,
          style: TextButton.styleFrom(foregroundColor: m.textPrimary),
          child: const Text('Upload'),
        ),
        if (onClear != null)
          IconButton(
            icon: Icon(Icons.delete_outline_rounded,
                size: 18, color: m.textSecondary),
            onPressed: onClear,
          ),
      ],
    );
  }
}
