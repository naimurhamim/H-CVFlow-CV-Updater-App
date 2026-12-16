import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/cv_document.dart';
import '../providers/cloud_sync_provider.dart';
import '../providers/cv_workspace_provider.dart';
import '../services/auth_service.dart';
import '../theme/mono_tokens.dart';
import '../widgets/app_animations.dart';
import '../widgets/app_toast.dart';
import '../widgets/cloud_sync_dialog.dart';
import '../widgets/export_dialog.dart';
import '../widgets/hcvflow_logo_mark.dart';
import '../widgets/mono_surface.dart';
import '../widgets/signature_pad_dialog.dart';
import 'receipt_editor_screen.dart';
import 'settings_screen.dart';

/// Calm, minimalist Mobile Hub with zero duplication:
/// 1) Slim Header  2) Calm Hero Card  3) Slim Role View Strip  4) Single Grouped Card.
class HubScreen extends StatelessWidget {
  const HubScreen({
    super.key,
    required this.onGoToEditor,
  });

  final VoidCallback onGoToEditor;

  Future<void> _showNewRoleViewDialog(
    BuildContext context,
    CvWorkspaceProvider ws,
  ) async {
    final nameCtrl = TextEditingController();
    final tagCtrl = TextEditingController();
    var layout = ws.activeLayout;

    final created = await showAppAnimatedDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setStateDialog) {
            final m = ctx.mono;
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Material(
                  color: Colors.transparent,
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: MonoSurface(
                      borderRadius: AppRadius.lg,
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'New Role View',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: nameCtrl,
                            decoration: const InputDecoration(
                              labelText: 'View Name',
                              hintText: 'e.g. Robotics / Backend',
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: tagCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Custom Tagline (optional)',
                            ),
                          ),
                          const SizedBox(height: 10),
                          SlidingSegmentedPill(
                            items: const [
                              (label: 'CV1', icon: Icons.article_outlined),
                              (label: 'CV2', icon: Icons.badge_outlined),
                            ],
                            selectedIndex:
                                layout == CvLayoutStyle.cv1Modern ? 0 : 1,
                            onSelected: (i) {
                              setStateDialog(() {
                                layout = i == 0
                                    ? CvLayoutStyle.cv1Modern
                                    : CvLayoutStyle.cv2Classic;
                              });
                            },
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
                                  child: const Text('Create'),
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
      },
    );

    if (created == true && nameCtrl.text.trim().isNotEmpty && context.mounted) {
      ws.createRoleView(
        name: nameCtrl.text,
        taglineOverride: tagCtrl.text,
        preferredLayout: layout,
      );
      showAppToast(context, 'Created view: ${nameCtrl.text.trim()}');
    }
    nameCtrl.dispose();
    tagCtrl.dispose();
  }

  Future<void> _pickProfilePhoto(
    BuildContext context,
    CvWorkspaceProvider ws,
  ) async {
    Provider.of<AuthService?>(context, listen: false)?.suppressNextAutoLock();
    final res = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['png', 'jpg', 'jpeg', 'webp'],
      withData: true,
    );
    final file = res?.files.firstOrNull;
    if (file?.bytes == null) return;
    ws.setProfileImage(file!.bytes!, filename: file.name);
    if (context.mounted) {
      showAppToast(context, 'Profile photo updated', type: AppToastType.success);
    }
  }

  Future<void> _pickSignatureImage(
    BuildContext context,
    CvWorkspaceProvider ws,
  ) async {
    Provider.of<AuthService?>(context, listen: false)?.suppressNextAutoLock();
    final res = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['png', 'jpg', 'jpeg', 'webp'],
      withData: true,
    );
    final file = res?.files.firstOrNull;
    if (file?.bytes == null) return;
    ws.setSignatureImage(file!.bytes!, filename: file.name);
    if (context.mounted) {
      showAppToast(context, 'Signature updated', type: AppToastType.success);
    }
  }

  Future<void> _showCv2AssetsDialog(BuildContext context) {
    return showAppAnimatedDialog<void>(
      context: context,
      builder: (ctx) {
        final m = ctx.mono;
        final ws = ctx.watch<CvWorkspaceProvider>();
        final hasPhoto = ws.master.images.profileBase64.isNotEmpty;
        final hasSign = ws.master.images.signatureBase64.isNotEmpty;

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Material(
              color: Colors.transparent,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: MonoSurface(
                  borderRadius: AppRadius.lg,
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const SizedBox(width: 32),
                          const Expanded(
                            child: Text(
                              'Photo & Signature',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          MonoCircleButton(
                            icon: Icons.close_rounded,
                            size: 32,
                            onTap: () => Navigator.of(ctx).pop(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Used when exporting CV2 Classic format.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: m.textSecondary),
                      ),
                      const SizedBox(height: 16),
                      _AssetModalRow(
                        icon: Icons.person_outline_rounded,
                        title: 'Profile Photo',
                        status: hasPhoto ? 'Ready' : 'Not set',
                        onUpload: () => _pickProfilePhoto(ctx, ws),
                        onRemove: hasPhoto
                            ? () {
                                ws.clearProfileImage();
                                showAppToast(ctx, 'Photo removed');
                              }
                            : null,
                      ),
                      Divider(height: 22, color: m.border),
                      _AssetModalRow(
                        icon: Icons.draw_outlined,
                        title: 'Signature',
                        status: hasSign ? 'Ready' : 'Not set',
                        onDraw: () async {
                          final png = await showSignaturePadDialog(ctx);
                          if (png != null && ctx.mounted) {
                            ws.setSignatureImage(png);
                            showAppToast(
                              ctx,
                              'Signature saved',
                              type: AppToastType.success,
                            );
                          }
                        },
                        onUpload: () => _pickSignatureImage(ctx, ws),
                        onRemove: hasSign
                            ? () {
                                ws.clearSignatureImage();
                                showAppToast(ctx, 'Signature removed');
                              }
                            : null,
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
  }

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
    final ws = context.watch<CvWorkspaceProvider>();
    final sync = context.watch<CloudSyncProvider>();

    final doc = ws.resolvedDoc;
    final projSec = doc.sections
        .where((s) => s.type == CvSectionType.entries)
        .firstOrNull;
    final certSec = doc.sections
        .where((s) => s.type == CvSectionType.bulletList)
        .firstOrNull;
    final activeProj = projSec?.visibleItemCount ?? 0;
    final activeCert = certSec?.visibleItemCount ?? 0;
    final layoutTag =
        ws.activeLayout == CvLayoutStyle.cv1Modern ? 'CV1' : 'CV2';
    final pageWord = ws.previewPageCount == 1 ? 'Page' : 'Pages';

    final hasPhoto = doc.images.profileBase64.isNotEmpty;
    final hasSign = doc.images.signatureBase64.isNotEmpty;
    final assetSubtitle = switch ((hasPhoto, hasSign)) {
      (true, true) => 'Photo & signature ready for CV2',
      (true, false) => 'Photo ready · Signature not set',
      (false, true) => 'Signature ready · Photo not set',
      _ => 'Optional for CV2 Classic layout',
    };

    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        10,
        16,
        AppLayout.navBottomClearance(context),
      ),
      children: [
        // 1. Slim Top Bar
        Row(
          children: [
            const HcvFlowLogoTile(size: 30),
            const SizedBox(width: 9),
            const Expanded(
              child: Text(
                'H-CVFlow',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                ),
              ),
            ),
            MonoCircleButton(
              icon: sync.isSignedIn
                  ? Icons.cloud_done_outlined
                  : Icons.cloud_outlined,
              tooltip: 'Google Drive Sync',
              onTap: () => showCloudSyncDialog(context),
            ),
            const SizedBox(width: 8),
            MonoCircleButton(
              icon: Icons.settings_outlined,
              tooltip: 'Settings',
              onTap: () {
                Navigator.of(context).push(
                  SlidePageRoute<void>(
                    builder: (_) => const SettingsScreen(),
                  ),
                );
              },
            ),
          ],
        ),
        const SizedBox(height: 16),

        // 2. Calm Monochrome Hero Card
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: m.heroBg,
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      ws.activeRoleView.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: m.heroSubFg,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          sync.isSignedIn
                              ? Icons.cloud_done_rounded
                              : Icons.cloud_off_rounded,
                          size: 13,
                          color: m.heroFg,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          sync.isSignedIn ? 'Synced' : 'Local',
                          style: TextStyle(
                            color: m.heroFg,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                doc.header.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: m.heroFg,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '$activeProj Projects · $activeCert Certs · ${ws.previewPageCount} $pageWord · $layoutTag',
                style: TextStyle(
                  color: m.heroSubFg,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: onGoToEditor,
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text(
                        'Edit CV',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFFFFFFF),
                        foregroundColor: const Color(0xFF111111),
                        elevation: 0,
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => showExportDialog(context),
                      icon: const Icon(Icons.download_rounded, size: 16),
                      label: const Text(
                        'Export',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: m.heroFg,
                        side: BorderSide(
                          color: Colors.white.withValues(alpha: 0.28),
                        ),
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 3. Slim Role View Strip
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final rv in ws.workspace.roleViews)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: GestureDetector(
                    onLongPress: rv.isMaster
                        ? null
                        : () {
                            ws.deleteRoleView(rv.id);
                            showAppToast(context, 'Deleted view ${rv.name}');
                          },
                    child: ChoiceChip(
                      label: Text(rv.name),
                      selected: ws.activeRoleView.id == rv.id,
                      onSelected: (_) {
                        ws.switchRoleView(rv.id);
                        showAppToast(context, 'Switched to ${rv.name}');
                      },
                    ),
                  ),
                ),
              ActionChip(
                avatar: const Icon(Icons.add_rounded, size: 16),
                label: const Text('View'),
                onPressed: () => _showNewRoleViewDialog(context, ws),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 4. Single Grouped Overview Card
        MonoSurface(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              _GroupedHubRow(
                icon: Icons.badge_outlined,
                title: 'Header & Contact',
                subtitle: doc.header.tagline.isEmpty
                    ? 'Name, headline & contact links'
                    : doc.header.tagline,
                onTap: () {
                  Navigator.of(context).push(
                    SlidePageRoute<void>(
                      builder: (_) => const ReceiptEditorScreen(
                        target: ReceiptEditorTarget.header(),
                      ),
                    ),
                  );
                },
              ),
              Divider(height: 1, color: m.border),
              _GroupedHubRow(
                icon: Icons.face_outlined,
                title: 'Photo & Signature',
                subtitle: assetSubtitle,
                onTap: () => _showCv2AssetsDialog(context),
              ),
              Divider(height: 1, color: m.border),
              _GroupedHubRow(
                icon: sync.isSignedIn
                    ? Icons.cloud_done_outlined
                    : Icons.cloud_sync_outlined,
                title: 'Google Drive Sync',
                subtitle: sync.profile?.email ??
                    (ws.workspace.isStarterPristine
                        ? 'Sign in to restore your cloud CV backup'
                        : 'Sign in with Gmail to back up & sync'),
                onTap: () => showCloudSyncDialog(context),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GroupedHubRow extends StatelessWidget {
  const _GroupedHubRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Icon(icon, size: 20, color: m.textPrimary),
            const SizedBox(width: 12),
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
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: m.textSecondary),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 18, color: m.textSecondary),
          ],
        ),
      ),
    );
  }
}

class _AssetModalRow extends StatelessWidget {
  const _AssetModalRow({
    required this.icon,
    required this.title,
    required this.status,
    required this.onUpload,
    this.onDraw,
    this.onRemove,
  });

  final IconData icon;
  final String title;
  final String status;
  final VoidCallback onUpload;
  final VoidCallback? onDraw;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
    return Row(
      children: [
        Icon(icon, size: 20, color: m.textPrimary),
        const SizedBox(width: 10),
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
                status,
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
          onPressed: onUpload,
          style: TextButton.styleFrom(foregroundColor: m.textPrimary),
          child: const Text('Upload'),
        ),
        if (onRemove != null)
          IconButton(
            icon: Icon(
              Icons.delete_outline_rounded,
              size: 18,
              color: m.textSecondary,
            ),
            onPressed: onRemove,
          ),
      ],
    );
  }
}
