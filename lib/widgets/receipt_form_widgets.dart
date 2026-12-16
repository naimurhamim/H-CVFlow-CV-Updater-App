import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/mono_tokens.dart';
import 'mono_surface.dart';

class ReceiptHeaderBar extends StatelessWidget {
  final String title;
  final String? subtitle;
  final VoidCallback? onClose;
  final Widget? trailing;

  const ReceiptHeaderBar({
    super.key,
    required this.title,
    this.subtitle,
    this.onClose,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.sm,
      ),
      child: Row(
        children: [
          MonoCircleButton(
            icon: Icons.close_rounded,
            tooltip: 'Close',
            size: 38,
            onTap: onClose ?? () => Navigator.maybePop(context),
          ),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty)
                  Text(
                    subtitle!,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      color: m.textSecondary,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
          trailing ?? const SizedBox(width: 38, height: 38),
        ],
      ),
    );
  }
}

class ReceiptSlipCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const ReceiptSlipCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
  });

  @override
  Widget build(BuildContext context) {
    return MonoSurface(
      padding: padding,
      borderRadius: AppRadius.lg,
      child: child,
    );
  }
}

class DashedReceiptDivider extends StatelessWidget {
  final double verticalPadding;
  final double dashWidth;
  final double dashGap;
  final double strokeWidth;

  const DashedReceiptDivider({
    super.key,
    this.verticalPadding = 14,
    this.dashWidth = 5,
    this.dashGap = 4,
    this.strokeWidth = 1,
  });

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: verticalPadding),
      child: SizedBox(
        width: double.infinity,
        height: strokeWidth,
        child: CustomPaint(
          painter: _DashedLinePainter(
            color: m.borderStrong,
            dashWidth: dashWidth,
            dashGap: dashGap,
            strokeWidth: strokeWidth,
          ),
        ),
      ),
    );
  }
}

class _DashedLinePainter extends CustomPainter {
  final Color color;
  final double dashWidth;
  final double dashGap;
  final double strokeWidth;

  const _DashedLinePainter({
    required this.color,
    required this.dashWidth,
    required this.dashGap,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    final y = size.height / 2;
    var x = 0.0;
    while (x < size.width) {
      final end = (x + dashWidth).clamp(0.0, size.width);
      canvas.drawLine(Offset(x, y), Offset(end, y), paint);
      x += dashWidth + dashGap;
    }
  }

  @override
  bool shouldRepaint(_DashedLinePainter old) =>
      old.color != color ||
      old.dashWidth != dashWidth ||
      old.dashGap != dashGap ||
      old.strokeWidth != strokeWidth;
}

class ReceiptKeyValueRow extends StatelessWidget {
  final String label;
  final Widget value;
  final VoidCallback? onTap;
  final bool showBottomBorder;

  const ReceiptKeyValueRow({
    super.key,
    required this.label,
    required this.value,
    this.onTap,
    this.showBottomBorder = true,
  });

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          constraints: const BoxConstraints(minHeight: 46),
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
          decoration: showBottomBorder
              ? BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: m.border, width: 0.8),
                  ),
                )
              : null,
          child: Row(
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 130),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    color: m.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: DefaultTextStyle.merge(
                    style: TextStyle(
                      fontSize: 13,
                      color: m.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                    child: value,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ReceiptChoiceChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const ReceiptChoiceChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? m.primary : m.surfaceSubtle,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(color: selected ? m.primary : m.border),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              color: selected ? m.onPrimary : m.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

InputDecoration receiptBorderlessDecoration({
  required String hintText,
  TextStyle? hintStyle,
  EdgeInsetsGeometry contentPadding = EdgeInsets.zero,
}) {
  return InputDecoration(
    hintText: hintText,
    hintStyle: hintStyle,
    filled: false,
    isDense: true,
    border: InputBorder.none,
    enabledBorder: InputBorder.none,
    focusedBorder: InputBorder.none,
    errorBorder: InputBorder.none,
    focusedErrorBorder: InputBorder.none,
    contentPadding: contentPadding,
  );
}

class ReceiptPrimaryButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;

  const ReceiptPrimaryButton({
    super.key,
    required this.label,
    this.icon,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
    final bottomPad = AppLayout.bottomSystemInset(context);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.md + bottomPad,
      ),
      child: BouncyTap(
        scaleDown: 0.98,
        child: SizedBox(
          width: double.infinity,
          height: 52,
          child: ElevatedButton(
            onPressed: onPressed == null
                ? null
                : () {
                    HapticFeedback.lightImpact();
                    onPressed!();
                  },
            style: ElevatedButton.styleFrom(
              backgroundColor: m.primary,
              foregroundColor: m.onPrimary,
              elevation: 0,
              shape: const StadiumBorder(),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 18),
                  const SizedBox(width: 8),
                ],
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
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
