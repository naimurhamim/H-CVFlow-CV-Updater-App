import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/mono_tokens.dart';
import 'app_animations.dart';
import 'mono_surface.dart';

/// Opens a compact centered Signature Pad dialog and returns crisp PNG bytes,
/// or `null` if cancelled.
Future<Uint8List?> showSignaturePadDialog(BuildContext context) {
  return showAppAnimatedDialog<Uint8List>(
    context: context,
    builder: (ctx) => const _SignaturePadDialog(),
  );
}

class _SignaturePadDialog extends StatefulWidget {
  const _SignaturePadDialog();

  @override
  State<_SignaturePadDialog> createState() => _SignaturePadDialogState();
}

class _SignaturePadDialogState extends State<_SignaturePadDialog> {
  final List<List<Offset>> _strokes = [];
  List<Offset>? _currentStroke;
  Size _canvasSize = const Size(340, 160);
  bool _saving = false;

  bool get _hasStrokes => _strokes.any((s) => s.isNotEmpty);

  Future<void> _savePng() async {
    if (!_hasStrokes || _saving) return;
    setState(() => _saving = true);
    try {
      const outW = 560.0;
      const outH = 200.0;
      final sx = outW / (_canvasSize.width <= 0 ? 340 : _canvasSize.width);
      final sy = outH / (_canvasSize.height <= 0 ? 160 : _canvasSize.height);

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(
        recorder,
        const Rect.fromLTWH(0, 0, outW, outH),
      );
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, outW, outH),
        Paint()..color = const Color(0xFFFFFFFF),
      );

      final paint = Paint()
        ..color = const Color(0xFF111111)
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;

      for (final stroke in _strokes) {
        if (stroke.isEmpty) continue;
        if (stroke.length == 1) {
          final p = Offset(stroke.first.dx * sx, stroke.first.dy * sy);
          canvas.drawCircle(p, 1.8, Paint()..color = const Color(0xFF111111));
          continue;
        }
        final path = Path()
          ..moveTo(stroke.first.dx * sx, stroke.first.dy * sy);
        for (var i = 1; i < stroke.length; i++) {
          path.lineTo(stroke[i].dx * sx, stroke[i].dy * sy);
        }
        canvas.drawPath(path, paint);
      }

      final picture = recorder.endRecording();
      final img = await picture.toImage(outW.toInt(), outH.toInt());
      final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
      if (mounted && byteData != null) {
        Navigator.of(context).pop(byteData.buffer.asUint8List());
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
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
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const SizedBox(width: 34),
                      const Expanded(
                        child: Text(
                          'Draw Signature',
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
                  const SizedBox(height: 6),
                  Text(
                    'Draw cleanly with mouse or finger for CV2 Classic.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12.5, color: m.textSecondary),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    height: 168,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFFFF),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: m.borderStrong),
                    ),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        _canvasSize =
                            Size(constraints.maxWidth, constraints.maxHeight);
                        return ClipRRect(
                          borderRadius: BorderRadius.circular(AppRadius.md),
                          child: GestureDetector(
                            onPanStart: (d) {
                              setState(() {
                                _currentStroke = [d.localPosition];
                                _strokes.add(_currentStroke!);
                              });
                            },
                            onPanUpdate: (d) {
                              setState(() {
                                _currentStroke?.add(d.localPosition);
                              });
                            },
                            onPanEnd: (_) => _currentStroke = null,
                            child: CustomPaint(
                              painter: _SigCanvasPainter(strokes: _strokes),
                              child: const SizedBox.expand(),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _hasStrokes
                              ? () => setState(() => _strokes.clear())
                              : null,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: m.textPrimary,
                            side: BorderSide(color: m.borderStrong),
                            shape: const StadiumBorder(),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          child: const Text(
                            'Clear',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton(
                          onPressed: _hasStrokes && !_saving ? _savePng : null,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: m.primary,
                            foregroundColor: m.onPrimary,
                            elevation: 0,
                            shape: const StadiumBorder(),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          child: Text(
                            _saving ? 'Saving...' : 'Use Signature',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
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

class _SigCanvasPainter extends CustomPainter {
  final List<List<Offset>> strokes;
  const _SigCanvasPainter({required this.strokes});

  @override
  void paint(Canvas canvas, Size size) {
    final guidePaint = Paint()
      ..color = const Color(0xFFE0E0E0)
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(20, size.height - 32),
      Offset(size.width - 20, size.height - 32),
      guidePaint,
    );

    final ink = Paint()
      ..color = const Color(0xFF111111)
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    for (final stroke in strokes) {
      if (stroke.isEmpty) continue;
      if (stroke.length == 1) {
        canvas.drawCircle(
            stroke.first, 1.4, Paint()..color = const Color(0xFF111111));
        continue;
      }
      final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
      for (var i = 1; i < stroke.length; i++) {
        path.lineTo(stroke[i].dx, stroke[i].dy);
      }
      canvas.drawPath(path, ink);
    }
  }

  @override
  bool shouldRepaint(_SigCanvasPainter old) => true;
}
