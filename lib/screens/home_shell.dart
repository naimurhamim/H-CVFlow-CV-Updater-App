import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/cv_document.dart';
import '../providers/cloud_sync_provider.dart';
import '../providers/cv_workspace_provider.dart';
import '../providers/update_provider.dart';
import '../services/update_service.dart';
import '../theme/mono_tokens.dart';
import '../widgets/app_animations.dart';
import '../widgets/app_toast.dart';
import '../widgets/cloud_sync_dialog.dart';
import '../widgets/export_dialog.dart';
import '../widgets/global_quick_search.dart';
import '../widgets/hcvflow_logo_mark.dart';
import '../widgets/mono_surface.dart';
import '../widgets/slide_indexed_stack.dart';
import 'editor_pane.dart';
import 'hub_screen.dart';
import 'preview_pane.dart';
import 'receipt_editor_screen.dart';
import 'settings_screen.dart';

/// Adaptive root shell:
/// - **Desktop (>= 860px)**: Split-Pane Studio (Top Bar + Left Section Deck + Right Live A4 Preview).
/// - **Mobile (< 860px)**: Floating Bottom Pill Dock (`Hub | Editor | Preview`) + Adaptive Action Button.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _mobileTab = 0;
  final GlobalKey _fabKey = GlobalKey();
  final GlobalKey _searchBtnKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ws = context.read<CvWorkspaceProvider>();
      if (ws.importedLegacyOnInit) {
        showAppToast(
          context,
          'Imported CV data cleanly',
          type: AppToastType.success,
        );
      }
      if (!kIsWeb) {
        unawaited(context.read<UpdateProvider>().checkSilently());
      }
    });
  }

  void _maybePresentLaunchUpdatePopup(BuildContext context, UpdateProvider upd) {
    if (!upd.shouldShowLaunchPopup) return;
    final info = upd.availableUpdate;
    if (info == null) return;
    upd.markLaunchPopupShown();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(UpdateService.showUpdateDialog(context, info));
    });
  }

  Future<void> _openNewProjectSlip({Rect? originRect}) async {
    final ws = context.read<CvWorkspaceProvider>();
    final targetSec = ws.master.sections
            .where((s) => s.type == CvSectionType.entries)
            .firstOrNull ??
        ws.master.sections
            .where((s) => s.type != CvSectionType.text)
            .firstOrNull;
    if (targetSec == null) return;

    await Navigator.of(context).push(
      BubbleRevealPageRoute<void>(
        originRect: originRect,
        originIcon: Icons.add_rounded,
        originIconEndTurns: 0.375,
        builder: (_) => ReceiptEditorScreen(
          target: ReceiptEditorTarget.sectionItem(targetSec.id),
        ),
      ),
    );
  }

  Future<void> _showNewViewDialog(
    BuildContext context,
    CvWorkspaceProvider ws,
  ) async {
    final nameCtrl = TextEditingController();
    final tagCtrl = TextEditingController();
    var layout = ws.activeLayout;

    final ok = await showAppAnimatedDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setD) {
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
                            'Create Role View',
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
                              hintText: 'e.g. Embedded & IoT',
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: tagCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Tagline Override (optional)',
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
                              setD(() {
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

    if (ok == true && nameCtrl.text.trim().isNotEmpty && context.mounted) {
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

  @override
  Widget build(BuildContext context) {
    final ws = context.watch<CvWorkspaceProvider>();
    final upd = context.watch<UpdateProvider>();
    _maybePresentLaunchUpdatePopup(context, upd);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
            showGlobalQuickSearch(
              context,
              originRect: rectFromKey(_searchBtnKey),
            ),
        const SingleActivator(LogicalKeyboardKey.keyE, control: true): () =>
            showExportDialog(context),
        const SingleActivator(LogicalKeyboardKey.keyZ, control: true): () {
          if (ws.canUndo) {
            ws.undo();
            showAppToast(context, 'Undid last edit');
          }
        },
        const SingleActivator(LogicalKeyboardKey.keyY, control: true): () {
          if (ws.canRedo) {
            ws.redo();
            showAppToast(context, 'Redid edit');
          }
        },
      },
      child: Focus(
        autofocus: true,
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= AppLayout.desktopBreakpoint) {
              return _buildDesktopStudio(context);
            }
            return _buildMobileShell(context);
          },
        ),
      ),
    );
  }

  // ==================== DESKTOP SPLIT-PANE STUDIO ====================

  Widget _buildDesktopStudio(BuildContext context) {
    final m = context.mono;
    final ws = context.watch<CvWorkspaceProvider>();
    final sync = context.watch<CloudSyncProvider>();
    final upd = context.watch<UpdateProvider>();

    final syncText = sync.status == SyncStatus.syncing
        ? 'Syncing'
        : sync.status == SyncStatus.conflict
            ? 'Conflict'
            : sync.isSignedIn
                ? 'Synced'
                : 'Sign in';

    return Scaffold(
      backgroundColor: m.bg,
      body: Column(
        children: [
          // Calm 6-item Monochrome Studio Top Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: m.surface,
              border: Border(bottom: BorderSide(color: m.border)),
            ),
            child: Row(
              children: [
                const HcvFlowLogoTile(size: 34),
                const SizedBox(width: 10),
                const Text(
                  'H-CVFlow',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(width: 14),

                // Compact Role View Dropdown Pill
                PopupMenuButton<String>(
                  tooltip: 'Switch Role View',
                  color: m.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    side: BorderSide(color: m.border),
                  ),
                  onSelected: (val) {
                    if (val == '__new__') {
                      _showNewViewDialog(context, ws);
                    } else if (val == '__delete_active__') {
                      final name = ws.activeRoleView.name;
                      ws.deleteRoleView(ws.activeRoleView.id);
                      showAppToast(context, 'Deleted view $name');
                    } else {
                      ws.switchRoleView(val);
                    }
                  },
                  itemBuilder: (_) => [
                    for (final rv in ws.workspace.roleViews)
                      PopupMenuItem<String>(
                        value: rv.id,
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                rv.name,
                                style: TextStyle(
                                  fontWeight: ws.activeRoleView.id == rv.id
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                            ),
                            if (ws.activeRoleView.id == rv.id)
                              Icon(Icons.check_rounded,
                                  size: 17, color: m.textPrimary),
                          ],
                        ),
                      ),
                    const PopupMenuDivider(),
                    const PopupMenuItem<String>(
                      value: '__new__',
                      child: Row(
                        children: [
                          Icon(Icons.add_rounded, size: 17),
                          SizedBox(width: 8),
                          Text('New Role View'),
                        ],
                      ),
                    ),
                    if (!ws.activeRoleView.isMaster)
                      PopupMenuItem<String>(
                        value: '__delete_active__',
                        child: Text('Delete "${ws.activeRoleView.name}"'),
                      ),
                  ],
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: m.surfaceSubtle,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      border: Border.all(color: m.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          ws.activeRoleView.name,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.expand_more_rounded,
                          size: 16,
                          color: m.textSecondary,
                        ),
                      ],
                    ),
                  ),
                ),

                const Spacer(),

                // Slim Sync Pill
                BouncyTap(
                  onTap: () => showCloudSyncDialog(context),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: m.surfaceSubtle,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      border: Border.all(color: m.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          sync.isSignedIn
                              ? Icons.cloud_done_outlined
                              : Icons.cloud_outlined,
                          size: 15,
                          color: m.textPrimary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          syncText,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),

                MonoCircleButton(
                  key: _searchBtnKey,
                  icon: Icons.search_rounded,
                  tooltip: 'Quick Search (Ctrl+K)',
                  size: 34,
                  onTap: () => showGlobalQuickSearch(
                    context,
                    originRect: rectFromKey(_searchBtnKey),
                  ),
                ),
                const SizedBox(width: 6),
                MonoCircleButton(
                  icon: Icons.settings_outlined,
                  tooltip: 'Settings',
                  size: 34,
                  onTap: () {
                    Navigator.of(context).push(
                      SlidePageRoute<void>(
                        builder: (_) => const SettingsScreen(),
                      ),
                    );
                  },
                ),
                const SizedBox(width: 10),
                BouncyTap(
                  onTap: () => showExportDialog(context),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 15,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: m.primary,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.download_rounded,
                            size: 16, color: m.onPrimary),
                        const SizedBox(width: 6),
                        Text(
                          'Export',
                          style: TextStyle(
                            color: m.onPrimary,
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          if (upd.showTopBanner && upd.availableUpdate != null)
            _UpdateBannerStrip(
              info: upd.availableUpdate!,
              onOpen: () =>
                  UpdateService.showUpdateDialog(context, upd.availableUpdate!),
              onDismiss: upd.dismissTopBanner,
            ),

          if (sync.pendingConflict != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: m.surfaceSubtle,
                border: Border(bottom: BorderSide(color: m.borderStrong)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.sync_problem_outlined, size: 17),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Cloud & local CV both changed offline.',
                      style:
                          TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                  TextButton(
                    onPressed: () => showCloudSyncDialog(context),
                    style: TextButton.styleFrom(foregroundColor: m.textPrimary),
                    child: const Text('Resolve Conflict'),
                  ),
                ],
              ),
            ),

          // Split-Pane Body
          Expanded(
            child: Row(
              children: [
                const Expanded(
                  flex: 5,
                  child: EditorPane(bottomPadding: 28, showToolbar: true),
                ),
                VerticalDivider(width: 1, color: m.border),
                const Expanded(
                  flex: 6,
                  child: PreviewPane(bottomPadding: 28),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ==================== MOBILE FLOATING PILL DOCK SHELL ====================

  Widget _buildMobileShell(BuildContext context) {
    final m = context.mono;
    final bottomInset = AppLayout.bottomSystemInset(context);
    final upd = context.watch<UpdateProvider>();

    final fabIcon = switch (_mobileTab) {
      0 => Icons.search_rounded,
      1 => Icons.add_rounded,
      _ => Icons.download_rounded,
    };
    final fabTooltip = switch (_mobileTab) {
      0 => 'Quick Search',
      1 => 'Add Project / Entry',
      _ => 'Export PDF / DOCX',
    };

    return Scaffold(
      backgroundColor: m.bg,
      body: Stack(
        children: [
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                if (upd.showTopBanner && upd.availableUpdate != null)
                  _UpdateBannerStrip(
                    info: upd.availableUpdate!,
                    onOpen: () => UpdateService.showUpdateDialog(
                      context,
                      upd.availableUpdate!,
                    ),
                    onDismiss: upd.dismissTopBanner,
                  ),
                Expanded(
                  child: SlideIndexedStack(
                    index: _mobileTab,
                    children: [
                      HubScreen(
                        onGoToEditor: () => setState(() => _mobileTab = 1),
                      ),
                      Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                            child: Row(
                              children: [
                                const Expanded(
                                  child: Text(
                                    'CV Editor',
                                    style: TextStyle(
                                      fontSize: 19,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                Consumer<CvWorkspaceProvider>(
                                  builder: (_, ws, _) => Row(
                                    children: [
                                      MonoCircleButton(
                                        icon: Icons.undo_rounded,
                                        size: 34,
                                        onTap: ws.canUndo ? ws.undo : null,
                                      ),
                                      const SizedBox(width: 6),
                                      MonoCircleButton(
                                        icon: Icons.redo_rounded,
                                        size: 34,
                                        onTap: ws.canRedo ? ws.redo : null,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: EditorPane(
                              bottomPadding:
                                  AppLayout.navBottomClearance(context),
                            ),
                          ),
                        ],
                      ),
                      PreviewPane(
                        bottomPadding: AppLayout.navBottomClearance(context),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Floating Bottom Pill Dock + Adaptive Circular Action Button
          Positioned(
            left: 16,
            right: 16,
            bottom: 12 + bottomInset,
            child: Row(
              children: [
                Expanded(
                  child: _FloatingPillDock(
                    selectedIndex: _mobileTab,
                    onSelected: (i) {
                      HapticFeedback.selectionClick();
                      setState(() => _mobileTab = i);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                BouncyTap(
                  onTap: () {
                    final rect = rectFromKey(_fabKey);
                    if (_mobileTab == 0) {
                      showGlobalQuickSearch(context, originRect: rect);
                    } else if (_mobileTab == 1) {
                      _openNewProjectSlip(originRect: rect);
                    } else {
                      showExportDialog(context);
                    }
                  },
                  child: Tooltip(
                    message: fabTooltip,
                    child: Container(
                      key: _fabKey,
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: m.primary,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: m.glassShadow,
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Icon(fabIcon, size: 22, color: m.onPrimary),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _UpdateBannerStrip extends StatelessWidget {
  const _UpdateBannerStrip({
    required this.info,
    required this.onOpen,
    required this.onDismiss,
  });

  final AppUpdateInfo info;
  final VoidCallback onOpen;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: m.primary,
        border: Border(bottom: BorderSide(color: m.borderStrong)),
      ),
      child: Row(
        children: [
          Icon(Icons.system_update_rounded, size: 16, color: m.onPrimary),
          const SizedBox(width: 8),
          Expanded(
            child: InkWell(
              onTap: onOpen,
              child: Text(
                'Update v${info.latestVersion} available · Tap to install',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: m.onPrimary,
                ),
              ),
            ),
          ),
          InkWell(
            onTap: onDismiss,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(Icons.close_rounded, size: 15, color: m.onPrimary),
            ),
          ),
        ],
      ),
    );
  }
}

class _FloatingPillDock extends StatelessWidget {
  const _FloatingPillDock({
    required this.selectedIndex,
    required this.onSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  static const _tabs = [
    (label: 'Hub', icon: Icons.home_outlined),
    (label: 'Editor', icon: Icons.edit_note_rounded),
    (label: 'Preview', icon: Icons.description_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
    return Container(
      height: 54,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: m.dockBg,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(
          color: m.isDark
              ? Colors.white.withValues(alpha: 0.16)
              : Colors.white.withValues(alpha: 0.12),
        ),
        boxShadow: [
          BoxShadow(
            color: m.glassShadow,
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final slotW = constraints.maxWidth / _tabs.length;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                left: selectedIndex * slotW,
                top: 0,
                bottom: 0,
                width: slotW,
                child: Container(
                  decoration: BoxDecoration(
                    color: m.dockActiveBg,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                ),
              ),
              Row(
                children: [
                  for (var i = 0; i < _tabs.length; i++)
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onSelected(i),
                        child: Center(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _tabs[i].icon,
                                size: 17,
                                color: i == selectedIndex
                                    ? m.dockActiveFg
                                    : m.dockInactive,
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  _tabs[i].label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: i == selectedIndex
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: i == selectedIndex
                                        ? m.dockActiveFg
                                        : m.dockInactive,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
