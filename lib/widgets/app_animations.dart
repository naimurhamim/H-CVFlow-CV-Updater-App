import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/mono_tokens.dart';

Rect? rectFromKey(GlobalKey key) {
  final ctx = key.currentContext;
  if (ctx == null) return null;
  final render = ctx.findRenderObject();
  if (render is! RenderBox || !render.hasSize) return null;
  final offset = render.localToGlobal(Offset.zero);
  return offset & render.size;
}

double computeCircularRevealRadius({
  required Size screenSize,
  required Rect originRect,
  required double progress,
}) {
  final startRadius = originRect.shortestSide / 2;
  final cx = originRect.center.dx;
  final cy = originRect.center.dy;
  final maxDx = math.max(cx.abs(), (screenSize.width - cx).abs());
  final maxDy = math.max(cy.abs(), (screenSize.height - cy).abs());
  final maxRadius = math.max(startRadius, math.sqrt(maxDx * maxDx + maxDy * maxDy));
  return ui.lerpDouble(startRadius, maxRadius, progress.clamp(0.0, 1.0))!;
}

/// Circular Ripple Bloom expand/minimize route originating from [originRect].
class BubbleRevealPageRoute<T> extends PageRouteBuilder<T> {
  final Rect? originRect;
  final IconData? originIcon;
  final double originIconEndTurns;

  BubbleRevealPageRoute({
    required WidgetBuilder builder,
    this.originRect,
    this.originIcon,
    this.originIconEndTurns = 0.375,
    super.transitionDuration = const Duration(milliseconds: 660),
    super.reverseTransitionDuration = const Duration(milliseconds: 600),
  }) : super(
          opaque: false,
          pageBuilder: (context, animation, secondaryAnimation) =>
              builder(context),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            final reduceMotion = MediaQuery.disableAnimationsOf(context);
            final rect = originRect;

            if (reduceMotion || rect == null || rect.isEmpty) {
              final fade = CurvedAnimation(
                parent: animation,
                curve: Curves.easeOut,
                reverseCurve: Curves.easeIn,
              );
              final scale = Tween<double>(begin: 0.96, end: 1.0).animate(
                CurvedAnimation(
                  parent: animation,
                  curve: Curves.easeOutCubic,
                  reverseCurve: Curves.easeInCubic,
                ),
              );
              return FadeTransition(
                opacity: fade,
                child: ScaleTransition(scale: scale, child: child),
              );
            }

            final m = context.mono;
            return AnimatedBuilder(
              animation: animation,
              child: child,
              builder: (context, pageChild) {
                final t = animation.value.clamp(0.0, 1.0);
                final settled =
                    t >= 0.999 && animation.status != AnimationStatus.reverse;
                if (settled) return pageChild!;

                final screenSize = MediaQuery.sizeOf(context);
                final curvedT = CurvedAnimation(
                  parent: animation,
                  curve: Curves.easeOutCubic,
                  reverseCurve: Curves.easeInCubic,
                ).value.clamp(0.0, 1.0);

                final radius = computeCircularRevealRadius(
                  screenSize: screenSize,
                  originRect: rect,
                  progress: curvedT,
                );
                final rimEnvelope = math.sin(math.pi * curvedT);
                final iconMorphT =
                    Curves.easeOutCubic.transform((t / 0.38).clamp(0.0, 1.0));
                final badgeOpacity = 1.0 -
                    Curves.easeOut
                        .transform(((t - 0.08) / 0.28).clamp(0.0, 1.0));
                final iconScale = ui.lerpDouble(1.0, 1.24, iconMorphT)!;
                final iconAngle =
                    originIconEndTurns * 2 * math.pi * iconMorphT;

                return IgnorePointer(
                  ignoring: animation.status == AnimationStatus.reverse,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ClipPath(
                        clipper: _CircularRevealClipper(
                          center: rect.center,
                          radius: radius,
                        ),
                        child: pageChild!,
                      ),
                      if (rimEnvelope > 0.01)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: CustomPaint(
                              painter: _CircularRippleRimPainter(
                                center: rect.center,
                                radius: radius,
                                color: m.textPrimary,
                                opacity: rimEnvelope * 0.35,
                              ),
                            ),
                          ),
                        ),
                      if (originIcon != null && badgeOpacity > 0.005)
                        Positioned.fromRect(
                          rect: rect,
                          child: IgnorePointer(
                            child: Opacity(
                              opacity: badgeOpacity,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: m.primary,
                                  shape: BoxShape.circle,
                                ),
                                child: Center(
                                  child: Transform.scale(
                                    scale: iconScale,
                                    child: Transform.rotate(
                                      angle: iconAngle,
                                      child: Icon(
                                        originIcon,
                                        size: 22,
                                        color: m.onPrimary,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            );
          },
        );
}

class _CircularRevealClipper extends CustomClipper<Path> {
  final Offset center;
  final double radius;

  const _CircularRevealClipper({required this.center, required this.radius});

  @override
  Path getClip(Size size) => Path()
    ..addOval(Rect.fromCircle(center: center, radius: math.max(0.0, radius)));

  @override
  bool shouldReclip(_CircularRevealClipper old) =>
      old.center != center || old.radius != radius;
}

class _CircularRippleRimPainter extends CustomPainter {
  final Offset center;
  final double radius;
  final Color color;
  final double opacity;

  const _CircularRippleRimPainter({
    required this.center,
    required this.radius,
    required this.color,
    required this.opacity,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (radius <= 0 || opacity <= 0.005) return;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = color.withValues(alpha: opacity),
    );
  }

  @override
  bool shouldRepaint(_CircularRippleRimPainter old) =>
      old.center != center ||
      old.radius != radius ||
      old.color != color ||
      old.opacity != opacity;
}

/// Smooth horizontal page-to-page slide transition matching mobile tabs.
class SlidePageRoute<T> extends PageRouteBuilder<T> {
  SlidePageRoute({
    required WidgetBuilder builder,
    super.transitionDuration = const Duration(milliseconds: 280),
    super.reverseTransitionDuration = const Duration(milliseconds: 240),
  }) : super(
          pageBuilder: (context, animation, secondaryAnimation) =>
              builder(context),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            if (MediaQuery.disableAnimationsOf(context)) return child;

            final incoming = Tween<Offset>(
              begin: const Offset(1.0, 0.0),
              end: Offset.zero,
            ).animate(
              CurvedAnimation(
                parent: animation,
                curve: Curves.easeOutCubic,
                reverseCurve: Curves.easeInCubic,
              ),
            );

            final outgoingShift = Tween<Offset>(
              begin: Offset.zero,
              end: const Offset(-0.18, 0.0),
            ).animate(
              CurvedAnimation(
                parent: secondaryAnimation,
                curve: Curves.easeOutCubic,
              ),
            );

            return SlideTransition(
              position: outgoingShift,
              child: SlideTransition(
                position: incoming,
                child: child,
              ),
            );
          },
        );
}

/// Global [PageTransitionsBuilder] providing smooth horizontal slides app-wide.
class AppSlidePageTransitionsBuilder extends PageTransitionsBuilder {
  const AppSlidePageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final incoming = Tween<Offset>(
      begin: const Offset(1.0, 0.0),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      ),
    );
    final outgoing = Tween<Offset>(
      begin: Offset.zero,
      end: const Offset(-0.18, 0.0),
    ).animate(
      CurvedAnimation(
        parent: secondaryAnimation,
        curve: Curves.easeOutCubic,
      ),
    );
    return SlideTransition(
      position: outgoing,
      child: SlideTransition(position: incoming, child: child),
    );
  }
}

/// Compact centered dialog with frosted backdrop blur and `0.88 -> 1.0` spring-pop.
Future<T?> showAppAnimatedDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  bool useRootNavigator = true,
}) {
  final m = context.mono;
  final reduceMotion = MediaQuery.disableAnimationsOf(context);
  final maxSigma = m.isDark ? 9.5 : 8.5;
  final barrierLabel =
      MaterialLocalizations.of(context).modalBarrierDismissLabel;

  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: barrierLabel,
    barrierColor: Colors.black.withValues(alpha: m.isDark ? 0.56 : 0.34),
    useRootNavigator: useRootNavigator,
    transitionDuration:
        reduceMotion ? Duration.zero : const Duration(milliseconds: 240),
    pageBuilder: (dialogCtx, _, _) => builder(dialogCtx),
    transitionBuilder: (ctx, animation, _, child) {
      if (reduceMotion) return child;
      final fade = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOut,
        reverseCurve: Curves.easeIn,
      );
      final scale = Tween<double>(begin: 0.88, end: 1.0).animate(
        CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutBack,
          reverseCurve: Curves.easeInCubic,
        ),
      );
      final sigma = maxSigma * fade.value;
      return Stack(
        children: [
          if (sigma > 0.1)
            Positioned.fill(
              child: IgnorePointer(
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          FadeTransition(
            opacity: fade,
            child: ScaleTransition(scale: scale, child: child),
          ),
        ],
      );
    },
  );
}

/// Shows a bottom sheet over a smoothly blurred background backdrop.
Future<T?> showAppBlurredBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
  bool useRootNavigator = true,
}) {
  final m = context.mono;
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    useRootNavigator: useRootNavigator,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: m.isDark ? 0.56 : 0.34),
    builder: (sheetCtx) {
      return BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 9, sigmaY: 9),
        child: builder(sheetCtx),
      );
    },
  );
}

/// Sliding highlight pill matching the floating bottom dock.
class SlidingSegmentedPill extends StatelessWidget {
  final List<({String label, IconData icon})> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  const SlidingSegmentedPill({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
    if (items.isEmpty) return const SizedBox.shrink();
    final safeIndex = selectedIndex.clamp(0, items.length - 1);

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: m.surfaceSubtle,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: m.border),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final slotWidth = constraints.maxWidth / items.length;
          return SizedBox(
            height: 36,
            child: Stack(
              children: [
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  left: safeIndex * slotWidth,
                  top: 0,
                  bottom: 0,
                  width: slotWidth,
                  child: Container(
                    decoration: BoxDecoration(
                      color: m.primary,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (var i = 0; i < items.length; i++)
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          onTap: () {
                            if (i != selectedIndex) {
                              HapticFeedback.selectionClick();
                            }
                            onSelected(i);
                          },
                          child: Center(
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 8),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    items[i].icon,
                                    size: 15,
                                    color: i == safeIndex
                                        ? m.onPrimary
                                        : m.textSecondary,
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      items[i].label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: i == safeIndex
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: i == safeIndex
                                            ? m.onPrimary
                                            : m.textSecondary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
