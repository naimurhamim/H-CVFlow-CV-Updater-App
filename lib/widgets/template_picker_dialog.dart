import 'package:flutter/material.dart';

import '../models/cv_document.dart';
import '../theme/mono_tokens.dart';
import 'app_animations.dart';
import 'mono_surface.dart';

/// Compact inline 4-template selector pill group for Role View dialogs.
class TemplateWrapPicker extends StatelessWidget {
  const TemplateWrapPicker({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  final CvLayoutStyle selected;
  final ValueChanged<CvLayoutStyle> onChanged;

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final style in CvLayoutStyle.values)
          InkWell(
            onTap: () => onChanged(style),
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 6,
              ),
              decoration: BoxDecoration(
                color: selected == style ? m.primary : m.surfaceSubtle,
                borderRadius: BorderRadius.circular(AppRadius.pill),
                border: Border.all(
                  color: selected == style ? m.primary : m.borderStrong,
                ),
              ),
              child: Text(
                style.label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: selected == style ? m.onPrimary : m.textPrimary,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Compact monochrome pill trigger showing the currently active CV template.
class TemplateSelectorChip extends StatelessWidget {
  const TemplateSelectorChip({
    super.key,
    required this.layout,
    required this.onTap,
    this.expand = false,
  });

  final CvLayoutStyle layout;
  final VoidCallback onTap;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
    return LayoutBuilder(
      builder: (context, constraints) {
        final showTag = constraints.maxWidth >= 210;
        final hPad = showTag ? 12.0 : 10.0;
        final labelText = Text(
          layout.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: showTag ? 12.5 : 12.0,
            fontWeight: FontWeight.w700,
            color: m.textPrimary,
          ),
        );

        return Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 7),
              decoration: BoxDecoration(
                color: m.surfaceSubtle,
                borderRadius: BorderRadius.circular(AppRadius.pill),
                border: Border.all(color: m.borderStrong),
              ),
              child: Row(
                mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
                children: [
                  Icon(
                    Icons.layers_outlined,
                    size: 15,
                    color: m.textPrimary,
                  ),
                  const SizedBox(width: 6),
                  if (expand)
                    Expanded(child: labelText)
                  else
                    Flexible(child: labelText),
                  if (showTag) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: m.surface,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        border: Border.all(color: m.border),
                      ),
                      child: Text(
                        layout.tag,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: m.textSecondary,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(width: 3),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 17,
                    color: m.textSecondary,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Opens a blurred 2x2 template chooser modal for CV1 through CV4.
Future<void> showTemplatePickerDialog(
  BuildContext context, {
  required CvLayoutStyle current,
  required ValueChanged<CvLayoutStyle> onSelected,
}) {
  return showAppAnimatedDialog<void>(
    context: context,
    builder: (ctx) => _TemplatePickerDialog(
      current: current,
      onSelected: onSelected,
    ),
  );
}

class _TemplatePickerDialog extends StatelessWidget {
  const _TemplatePickerDialog({
    required this.current,
    required this.onSelected,
  });

  final CvLayoutStyle current;
  final ValueChanged<CvLayoutStyle> onSelected;

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
    const styles = CvLayoutStyle.values;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Material(
            color: Colors.transparent,
            child: MonoSurface(
              borderRadius: AppRadius.lg,
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'CV Template',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      MonoCircleButton(
                        icon: Icons.close_rounded,
                        size: 32,
                        tooltip: 'Close',
                        onTap: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'All templates export 100% offline to PDF & DOCX',
                    style: TextStyle(
                      fontSize: 12,
                      color: m.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _TemplateCard(
                          style: styles[0],
                          selected: current == styles[0],
                          onTap: () {
                            onSelected(styles[0]);
                            Navigator.of(context).pop();
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _TemplateCard(
                          style: styles[1],
                          selected: current == styles[1],
                          onTap: () {
                            onSelected(styles[1]);
                            Navigator.of(context).pop();
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _TemplateCard(
                          style: styles[2],
                          selected: current == styles[2],
                          onTap: () {
                            onSelected(styles[2]);
                            Navigator.of(context).pop();
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _TemplateCard(
                          style: styles[3],
                          selected: current == styles[3],
                          onTap: () {
                            onSelected(styles[3]);
                            Navigator.of(context).pop();
                          },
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
  }
}

class _TemplateCard extends StatelessWidget {
  const _TemplateCard({
    required this.style,
    required this.selected,
    required this.onTap,
  });

  final CvLayoutStyle style;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
    return BouncyTap(
      onTap: onTap,
      scaleDown: 0.97,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: selected ? m.surfaceElevated : m.surfaceSubtle,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
            color: selected ? m.primary : m.border,
            width: selected ? 2.0 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: selected ? m.primary : m.surface,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    border: Border.all(
                      color: selected ? m.primary : m.borderStrong,
                    ),
                  ),
                  child: Text(
                    style.shortCode,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: selected ? m.onPrimary : m.textPrimary,
                    ),
                  ),
                ),
                const Spacer(),
                if (selected)
                  Icon(
                    Icons.check_circle_rounded,
                    size: 16,
                    color: m.primary,
                  )
                else
                  Text(
                    style.tag,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: m.textSecondary,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            _MiniTemplateWireframe(style: style),
            const SizedBox(height: 8),
            Text(
              style.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: m.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              style.subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                height: 1.25,
                color: m.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Miniature pure-B&W wireframe preview highlighting each template's visual grammar.
class _MiniTemplateWireframe extends StatelessWidget {
  const _MiniTemplateWireframe({required this.style});

  final CvLayoutStyle style;

  static const _ink = Color(0xFF141414);
  static const _midInk = Color(0xFF6B6B73);
  static const _lightBar = Color(0xFFDCDCE2);
  static const _execBand = Color(0xFFEAEAEF);

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 76,
      width: double.infinity,
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFD4D4DC)),
      ),
      child: switch (style) {
        CvLayoutStyle.cv1Modern => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(child: _Bar(w: 58, h: 4.5, color: _ink)),
              const SizedBox(height: 3),
              const Center(child: _Bar(w: 84, h: 2.2, color: _midInk)),
              const SizedBox(height: 6),
              Container(height: 1, color: _ink),
              const SizedBox(height: 5),
              const _Bar(w: 72, h: 2.5, color: _ink),
              const SizedBox(height: 3),
              const _Bar(w: 96, h: 2, color: _lightBar),
              const SizedBox(height: 2.5),
              const _Bar(w: 82, h: 2, color: _lightBar),
              const SizedBox(height: 6),
              Container(height: 1, color: _ink),
              const SizedBox(height: 4),
              const _Bar(w: 64, h: 2.2, color: _lightBar),
            ],
          ),
        CvLayoutStyle.cv2Classic => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _Bar(w: 54, h: 4, color: _ink),
                        SizedBox(height: 3),
                        _Bar(w: 68, h: 2, color: _midInk),
                        SizedBox(height: 2.5),
                        _Bar(w: 58, h: 2, color: _lightBar),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    width: 17,
                    height: 20,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0F0F5),
                      border: Border.all(color: _midInk, width: 0.8),
                    ),
                    child: const Icon(
                      Icons.person_outline,
                      size: 11,
                      color: _midInk,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Container(height: 0.9, color: _ink),
              const SizedBox(height: 4),
              const _Bar(w: 86, h: 2, color: _lightBar),
              const SizedBox(height: 3),
              const _Bar(w: 72, h: 2, color: _lightBar),
              const Spacer(),
              const Align(
                alignment: Alignment.centerRight,
                child: _Bar(w: 24, h: 1.5, color: _ink),
              ),
            ],
          ),
        CvLayoutStyle.cv3IvyAts => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(
                child: Text(
                  'ALEXANDER',
                  style: TextStyle(
                    fontFamily: 'PTSerif',
                    fontSize: 6.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                    color: _ink,
                    height: 1.0,
                  ),
                ),
              ),
              const SizedBox(height: 2.5),
              const Center(child: _Bar(w: 88, h: 1.8, color: _midInk)),
              const SizedBox(height: 5),
              Container(height: 0.8, color: _ink),
              const SizedBox(height: 4),
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _Bar(w: 50, h: 2.4, color: _ink),
                  _Bar(w: 22, h: 2, color: _midInk),
                ],
              ),
              const SizedBox(height: 3),
              const _Bar(w: 94, h: 1.8, color: _lightBar),
              const SizedBox(height: 5),
              Container(height: 0.8, color: _ink),
              const SizedBox(height: 4),
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _Bar(w: 44, h: 2.4, color: _ink),
                  _Bar(w: 20, h: 2, color: _midInk),
                ],
              ),
              const SizedBox(height: 3),
              const _Bar(w: 80, h: 1.8, color: _lightBar),
            ],
          ),
        CvLayoutStyle.cv4Executive => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'EXECUTIVE',
                style: TextStyle(
                  fontFamily: 'PTSerif',
                  fontSize: 6.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                  color: _ink,
                  height: 1.0,
                ),
              ),
              const SizedBox(height: 2.5),
              const _Bar(w: 74, h: 1.8, color: _midInk),
              const SizedBox(height: 3.5),
              Container(height: 1.4, color: _ink),
              const SizedBox(height: 1),
              Container(height: 0.5, color: _midInk),
              const SizedBox(height: 5),
              Container(
                height: 6,
                color: _execBand,
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: const _Bar(w: 28, h: 2.2, color: _ink),
              ),
              const SizedBox(height: 3.5),
              const _Bar(w: 92, h: 2, color: _lightBar),
              const SizedBox(height: 5),
              Container(
                height: 6,
                color: _execBand,
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: const _Bar(w: 34, h: 2.2, color: _ink),
              ),
            ],
          ),
      },
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.w, required this.h, required this.color});

  final double w;
  final double h;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}
