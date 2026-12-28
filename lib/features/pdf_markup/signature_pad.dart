import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../shared/adaptive.dart';
import 'mark.dart';
import 'signature.dart';

/// Null when the user leaves without a signature.
Future<Signature?> drawSignature(BuildContext context) =>
    Navigator.push<Signature>(
      context,
      MaterialPageRoute(builder: (_) => const _SignaturePad()),
    );

class _SignaturePad extends StatefulWidget {
  const _SignaturePad();

  @override
  State<_SignaturePad> createState() => _SignaturePadState();
}

class _SignaturePadState extends State<_SignaturePad> {
  final _lines = <List<Offset>>[];
  int? _finger;

  void _start(PointerDownEvent event) {
    if (_finger != null) return;
    _finger = event.pointer;
    setState(() => _lines.add([event.localPosition]));
  }

  void _move(PointerMoveEvent event) {
    if (event.pointer != _finger) return;
    setState(() => _lines.last.add(event.localPosition));
  }

  void _end(PointerEvent event) {
    if (event.pointer == _finger) _finger = null;
  }

  void _finish() => Navigator.pop(context, Signature.fromDrawing(_lines));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.yourSignature),
        actions: [
          TextButton(
            onPressed: _lines.isEmpty ? null : () => setState(_lines.clear),
            child: Text(context.l10n.clear),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: BarButton(
              label: context.l10n.done,
              onPressed: _lines.isEmpty ? null : _finish,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Listener(
                  onPointerDown: _start,
                  onPointerMove: _move,
                  onPointerUp: _end,
                  onPointerCancel: _end,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: CustomPaint(
                      size: Size.infinite,
                      painter: _PadPainter(_lines),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                context.l10n.signatureHint,
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// White like paper in the dark theme too.
class _PadPainter extends CustomPainter {
  const _PadPainter(this.lines);

  final List<List<Offset>> lines;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(Colors.white, BlendMode.src);
    final base = size.height * 0.65;
    canvas.drawLine(
      Offset(24, base),
      Offset(size.width - 24, base),
      Paint()..color = Colors.black26,
    );
    final pen = Paint()
      ..color = const Color(0xFF1A3FBF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = Signature.penWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final line in lines) {
      canvas.drawPath(Path()..addPolygon(smoothLine(line), false), pen);
    }
  }

  @override
  bool shouldRepaint(_PadPainter old) => true;
}
