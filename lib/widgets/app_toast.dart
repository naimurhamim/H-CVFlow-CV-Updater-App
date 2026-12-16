import 'package:flutter/material.dart';

enum AppToastType { info, success, error }

class AppToast {
  static OverlayEntry? _activeEntry;

  static void dismissCurrent() {
    final current = _activeEntry;
    _activeEntry = null;
    if (current != null && current.mounted) {
      current.remove();
    }
  }
}

/// Shows Naim's signature Top Morphing Pill Toast at `topInset + 36`
/// with a `2.2px` shrinking bottom progress bar and NO close button.
void showAppToast(
  BuildContext context,
  String message, {
  AppToastType type = AppToastType.info,
  Duration duration = const Duration(milliseconds: 2800),
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null || !overlay.mounted) return;

  final isDark = Theme.of(context).brightness == Brightness.dark;
  final topInset = MediaQuery.maybeViewPaddingOf(context)?.top ??
      MediaQuery.viewPaddingOf(overlay.context).top;
  final textTheme = Theme.of(context).textTheme;

  AppToast.dismissCurrent();

  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _TopMorphingToast(
      message: message,
      type: type,
      duration: duration,
      topInset: topInset,
      isDark: isDark,
      textTheme: textTheme,
      onDismissed: () {
        if (AppToast._activeEntry == entry) {
          AppToast._activeEntry = null;
        }
        if (entry.mounted) entry.remove();
      },
    ),
  );

  AppToast._activeEntry = entry;
  overlay.insert(entry);
}

class _TopMorphingToast extends StatefulWidget {
  const _TopMorphingToast({
    required this.message,
    required this.type,
    required this.duration,
    required this.topInset,
    required this.isDark,
    required this.textTheme,
    required this.onDismissed,
  });

  final String message;
  final AppToastType type;
  final Duration duration;
  final double topInset;
  final bool isDark;
  final TextTheme textTheme;
  final VoidCallback onDismissed;

  @override
  State<_TopMorphingToast> createState() => _TopMorphingToastState();
}

class _TopMorphingToastState extends State<_TopMorphingToast>
    with TickerProviderStateMixin {
  late final AnimationController _morphController;
  late final AnimationController _progressController;

  late final Animation<double> _dropFade;
  late final Animation<Offset> _dropSlide;
  late final Animation<double> _pillScale;
  late final Animation<double> _iconPop;
  late final Animation<double> _expandWidth;
  late final Animation<double> _labelOpacity;

  bool _dismissing = false;

  @override
  void initState() {
    super.initState();
    _morphController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 440),
      reverseDuration: const Duration(milliseconds: 220),
    );
    _dropFade = CurvedAnimation(
      parent: _morphController,
      curve: const Interval(0.0, 0.35, curve: Curves.easeOut),
      reverseCurve: Curves.easeIn,
    );
    _dropSlide = Tween<Offset>(
      begin: const Offset(0, -0.55),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _morphController,
      curve: const Interval(0.0, 0.5, curve: Curves.easeOutCubic),
      reverseCurve: Curves.easeInCubic,
    ));
    _pillScale = Tween<double>(begin: 0.72, end: 1.0).animate(CurvedAnimation(
      parent: _morphController,
      curve: const Interval(0.0, 0.48, curve: Curves.easeOutBack),
      reverseCurve: Curves.easeIn,
    ));
    _iconPop = Tween<double>(begin: 0.35, end: 1.0).animate(CurvedAnimation(
      parent: _morphController,
      curve: const Interval(0.08, 0.58, curve: Curves.easeOutBack),
      reverseCurve: Curves.easeIn,
    ));
    _expandWidth = CurvedAnimation(
      parent: _morphController,
      curve: const Interval(0.16, 0.92, curve: Curves.easeOutCubic),
      reverseCurve: Curves.easeInCubic,
    );
    _labelOpacity = CurvedAnimation(
      parent: _morphController,
      curve: const Interval(0.28, 1.0, curve: Curves.easeOut),
      reverseCurve: Curves.easeIn,
    );

    _progressController = AnimationController(
      vsync: this,
      duration: widget.duration,
    )..addStatusListener((s) {
        if (s == AnimationStatus.completed) _dismiss();
      });

    _morphController.forward();
    _progressController.forward();
  }

  @override
  void dispose() {
    _progressController.dispose();
    _morphController.dispose();
    super.dispose();
  }

  Future<void> _dismiss() async {
    if (_dismissing) return;
    _dismissing = true;
    if (_progressController.isAnimating) _progressController.stop();
    try {
      await _morphController.reverse();
    } catch (_) {}
    if (mounted) widget.onDismissed();
  }

  void _finishImmediate() {
    if (_dismissing) return;
    _dismissing = true;
    _progressController.stop();
    widget.onDismissed();
  }

  IconData _icon() {
    switch (widget.type) {
      case AppToastType.success:
        return Icons.check_rounded;
      case AppToastType.error:
        return Icons.error_outline_rounded;
      case AppToastType.info:
        return Icons.info_outline_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bg =
        widget.isDark ? const Color(0xFFF4F4F4) : const Color(0xFF111111);
    final border =
        widget.isDark ? const Color(0xFFD0D0D0) : const Color(0xFF2D2D2D);
    final fg =
        widget.isDark ? const Color(0xFF111111) : const Color(0xFFFFFFFF);
    final track =
        widget.isDark ? const Color(0x22111111) : const Color(0x2EFFFFFF);

    return Positioned(
      top: widget.topInset + 36,
      left: 16,
      right: 16,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Dismissible(
            key: const ValueKey('app_top_toast_dismissible'),
            direction: DismissDirection.up,
            onDismissed: (_) => _finishImmediate(),
            child: GestureDetector(
              onTap: _dismiss,
              child: SlideTransition(
                position: _dropSlide,
                child: FadeTransition(
                  opacity: _dropFade,
                  child: ScaleTransition(
                    scale: _pillScale,
                    child: Material(
                      color: Colors.transparent,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(22),
                        child: Container(
                          decoration: BoxDecoration(
                            color: bg,
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: border),
                          ),
                          child: Stack(
                            children: [
                              Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(10, 9, 16, 11),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    ScaleTransition(
                                      scale: _iconPop,
                                      child: Container(
                                        width: 26,
                                        height: 26,
                                        decoration: BoxDecoration(
                                          color: fg,
                                          shape: BoxShape.circle,
                                        ),
                                        alignment: Alignment.center,
                                        child: Icon(_icon(), size: 15, color: bg),
                                      ),
                                    ),
                                    Flexible(
                                      child: SizeTransition(
                                        sizeFactor: _expandWidth,
                                        axis: Axis.horizontal,
                                        axisAlignment: -1.0,
                                        child: FadeTransition(
                                          opacity: _labelOpacity,
                                          child: Padding(
                                            padding:
                                                const EdgeInsets.only(left: 10),
                                            child: ConstrainedBox(
                                              constraints:
                                                  const BoxConstraints(
                                                maxWidth: 310,
                                              ),
                                              child: Text(
                                                widget.message,
                                                maxLines: 3,
                                                overflow: TextOverflow.ellipsis,
                                                style: widget
                                                    .textTheme.bodyMedium
                                                    ?.copyWith(
                                                  color: fg,
                                                  fontWeight: FontWeight.w600,
                                                  height: 1.25,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: 0,
                                child: SizedBox(
                                  height: 2.2,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(color: track),
                                    child: AnimatedBuilder(
                                      animation: _progressController,
                                      builder: (context, _) {
                                        final remaining =
                                            (1.0 - _progressController.value)
                                                .clamp(0.0, 1.0);
                                        return FractionallySizedBox(
                                          alignment: Alignment.centerLeft,
                                          widthFactor: remaining,
                                          child: Container(color: fg),
                                        );
                                      },
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
