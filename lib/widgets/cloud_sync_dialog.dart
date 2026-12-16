import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../providers/cloud_sync_provider.dart';
import '../services/auth_service.dart';
import '../theme/mono_tokens.dart';
import 'app_animations.dart';
import 'app_toast.dart';
import 'mono_surface.dart';

/// Opens the compact centered Own-Gmail Google Drive `appDataFolder` Sync dialog.
Future<void> showCloudSyncDialog(BuildContext context) {
  return showAppAnimatedDialog<void>(
    context: context,
    builder: (ctx) => const _CloudSyncDialog(),
  );
}

class _CloudSyncDialog extends StatelessWidget {
  const _CloudSyncDialog();

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
    final sync = context.watch<CloudSyncProvider>();
    final profile = sync.profile;
    final conflict = sync.pendingConflict;

    final syncTimeStr = sync.lastSyncedAt == null
        ? 'Never synced yet'
        : DateFormat('MMM d, h:mm a').format(sync.lastSyncedAt!.toLocal());

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Material(
          color: Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: MonoSurface(
              borderRadius: AppRadius.lg,
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const SizedBox(width: 34),
                        const Expanded(
                          child: Text(
                            'Google Drive Sync',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        MonoCircleButton(
                          icon: Icons.close_rounded,
                          size: 34,
                          onTap: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (profile != null) ...[
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: m.heroBg,
                          borderRadius: BorderRadius.circular(AppRadius.md),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 20,
                              backgroundColor: m.onPrimary.withValues(alpha: 0.16),
                              foregroundColor: m.heroFg,
                              child: Text(
                                (profile.displayName?.isNotEmpty == true
                                        ? profile.displayName![0]
                                        : profile.email[0])
                                    .toUpperCase(),
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    profile.email,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: m.heroFg,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Drive appDataFolder · $syncTimeStr',
                                    style: TextStyle(
                                      color: m.heroSubFg,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ] else ...[
                      MonoSurface(
                        subtle: true,
                        borderRadius: AppRadius.md,
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Private Google Drive Backup',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Syncs your CV master data, Role Views, photo, signature, and passcode privately inside your own Gmail Drive.',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: m.textSecondary,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (conflict != null) ...[
                      MonoSurface(
                        borderColor: m.primary,
                        borderRadius: AppRadius.md,
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              'Sync Conflict Detected',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Both this device and Google Drive have newer changes.',
                              style: TextStyle(
                                fontSize: 12,
                                color: m.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 10),
                            ElevatedButton(
                              onPressed: () async {
                                await sync.resolveConflictKeepLocal();
                                if (context.mounted) {
                                  showAppToast(context, 'Uploaded this device to Drive');
                                }
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: m.primary,
                                foregroundColor: m.onPrimary,
                                elevation: 0,
                                shape: const StadiumBorder(),
                              ),
                              child: const Text('Keep This Device'),
                            ),
                            const SizedBox(height: 6),
                            OutlinedButton(
                              onPressed: () async {
                                await sync.resolveConflictKeepCloud();
                                if (context.mounted) {
                                  showAppToast(context, 'Restored cloud CV copy');
                                }
                              },
                              style: OutlinedButton.styleFrom(
                                foregroundColor: m.textPrimary,
                                side: BorderSide(color: m.borderStrong),
                                shape: const StadiumBorder(),
                              ),
                              child: const Text('Use Cloud Copy'),
                            ),
                            const SizedBox(height: 6),
                            OutlinedButton(
                              onPressed: () async {
                                await sync.resolveConflictKeepBoth();
                                if (context.mounted) {
                                  showAppToast(context, 'Saved cloud copy as Role View');
                                }
                              },
                              style: OutlinedButton.styleFrom(
                                foregroundColor: m.textPrimary,
                                side: BorderSide(color: m.borderStrong),
                                shape: const StadiumBorder(),
                              ),
                              child: const Text('Keep Both (New Role View)'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (sync.lastError != null &&
                        sync.lastError!.trim().isNotEmpty) ...[
                      MonoSurface(
                        subtle: true,
                        borderColor: m.borderStrong,
                        borderRadius: AppRadius.sm,
                        padding: const EdgeInsets.all(10),
                        child: Text(
                          sync.lastError!,
                          style: TextStyle(
                            fontSize: 12,
                            color: m.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (profile == null) ...[
                      ElevatedButton.icon(
                        onPressed: sync.status == SyncStatus.syncing
                            ? null
                            : () async {
                                Provider.of<AuthService?>(
                                  context,
                                  listen: false,
                                )?.suppressNextAutoLock();
                                final ok = await sync.signIn();
                                if (ok && context.mounted) {
                                  showAppToast(
                                    context,
                                    'Connected & synced with Gmail',
                                    type: AppToastType.success,
                                  );
                                }
                              },
                        icon: const Icon(Icons.login_rounded, size: 18),
                        label: Text(
                          sync.status == SyncStatus.syncing
                              ? 'Connecting...'
                              : 'Sign in with Google',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: m.primary,
                          foregroundColor: m.onPrimary,
                          elevation: 0,
                          shape: const StadiumBorder(),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                        ),
                      ),
                    ] else ...[
                      ElevatedButton.icon(
                        onPressed: sync.status == SyncStatus.syncing
                            ? null
                            : () async {
                                await sync.syncNow(promptIfNecessary: true);
                                if (context.mounted &&
                                    sync.status == SyncStatus.synced) {
                                  showAppToast(
                                    context,
                                    'Synced with ${profile.email}',
                                    type: AppToastType.success,
                                  );
                                }
                              },
                        icon: const Icon(Icons.sync_rounded, size: 17),
                        label: Text(
                          sync.status == SyncStatus.syncing
                              ? 'Syncing...'
                              : 'Sync Now',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: m.primary,
                          foregroundColor: m.onPrimary,
                          elevation: 0,
                          shape: const StadiumBorder(),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: () async {
                          await sync.signOutAndWipeLocal();
                          if (context.mounted) {
                            Navigator.of(context).pop();
                            showAppToast(
                              context,
                              'Signed out & local data wiped',
                            );
                          }
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: m.textPrimary,
                          side: BorderSide(color: m.borderStrong),
                          shape: const StadiumBorder(),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                        ),
                        child: const Text(
                          'Sign Out & Wipe Local Data',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
