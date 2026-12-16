import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/mono_tokens.dart';

/// Tactile press-bounce scale wrapper.
class BouncyTap extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scaleDown;

  const BouncyTap({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scaleDown = 0.94,
  });

  @override
  State<BouncyTap> createState() => _BouncyTapState();
}

class _BouncyTapState extends State<BouncyTap> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final child = AnimatedScale(
      scale: _pressed ? widget.scaleDown : 1.0,
      duration: const Duration(milliseconds: 130),
      curve: Curves.easeOutCubic,
      child: widget.child,
    );

    if (widget.onTap == null && widget.onLongPress == null) {
      return GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        child: child,
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: () {
        HapticFeedback.selectionClick();
        widget.onTap?.call();
      },
      onLongPress: widget.onLongPress,
      child: child,
    );
  }
}

/// Clean monochrome surface card with crisp hairline border.
class MonoSurface extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double borderRadius;
  final bool subtle;
  final Color? borderColor;

  const MonoSurface({
    super.key,
    required this.child,
    this.padding,
    this.borderRadius = AppRadius.md,
    this.subtle = false,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: subtle ? m.surfaceSubtle : m.surface,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: borderColor ?? m.border),
      ),
      child: child,
    );
  }
}

/// Circular monochrome icon button used in headers and receipt slips.
class MonoCircleButton extends StatelessWidget {
  final IconData icon;
  final String? tooltip;
  final double size;
  final VoidCallback? onTap;
  final bool inverted;

  const MonoCircleButton({
    super.key,
    required this.icon,
    this.tooltip,
    this.size = 38,
    this.onTap,
    this.inverted = false,
  });

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
    final btn = Material(
      color: inverted ? m.primary : m.surfaceSubtle,
      shape: CircleBorder(
        side: BorderSide(color: inverted ? m.primary : m.border),
      ),
      child: InkWell(
        onTap: onTap == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                onTap!();
              },
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(
            icon,
            size: size * 0.48,
            color: inverted ? m.onPrimary : m.textPrimary,
          ),
        ),
      ),
    );
    if (tooltip != null && tooltip!.isNotEmpty) {
      return Tooltip(message: tooltip!, child: btn);
    }
    return btn;
  }
}
