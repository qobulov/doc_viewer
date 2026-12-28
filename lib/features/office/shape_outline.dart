import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:xml/xml.dart';

import 'office_package.dart';

/// The form of a shape in Word and PowerPoint: a name such as "rect" or
/// "rightArrow", or lines of its own. Holds only plain values, so that it can
/// come from an isolate.
class ShapeOutline {
  const ShapeOutline(
    this.name, {
    this.adjust = const [],
    this.isFlippedX = false,
    this.isFlippedY = false,
    this.startArrow,
    this.endArrow,
    this.dash = const [],
    this.drawn = const [],
  });

  /// From the properties ("spPr") of a shape.
  factory ShapeOutline.of(XmlElement? properties, {String usual = 'rect'}) {
    final transform = properties?.child('xfrm');
    final form = properties?.child('prstGeom');
    final line = properties?.child('ln');
    final own = properties?.path(['custGeom', 'pathLst']);
    return ShapeOutline(
      own == null ? form?.attribute('prst') ?? usual : 'own',
      adjust: [
        for (final value
            in form?.child('avLst')?.childrenNamed('gd') ??
                const <XmlElement>[])
          (int.tryParse(value.attribute('fmla')?.split(' ').last ?? '') ?? 0) /
              100000,
      ],
      isFlippedX: _isOn(transform?.attribute('flipH')),
      isFlippedY: _isOn(transform?.attribute('flipV')),
      startArrow: _arrow(line?.child('headEnd')),
      endArrow: _arrow(line?.child('tailEnd')),
      dash: dashNamed(line?.child('prstDash')?.attribute('val')),
      drawn: [
        for (final path in own?.childrenNamed('path') ?? const <XmlElement>[])
          DrawnPath.of(path, transform?.child('ext')),
      ],
    );
  }

  final String name;

  /// The numbers that change the form, each a part of its size.
  final List<double> adjust;
  final bool isFlippedX;
  final bool isFlippedY;

  /// "triangle", "arrow" and others; null when the line just ends.
  final String? startArrow;
  final String? endArrow;

  /// Lengths of the line and of the space, in widths of the line.
  final List<double> dash;
  final List<DrawnPath> drawn;

  static bool _isOn(String? value) => value == '1' || value == 'true';

  static String? _arrow(XmlElement? end) => switch (end?.attribute('type')) {
    'none' => null,
    final type => type,
  };

  /// Works for the names of both the new and the old format.
  static List<double> dashNamed(String? name) => switch (name?.toLowerCase()) {
    null || 'solid' => const [],
    'dot' || 'sysdot' || '1 1' => const [1, 1.5],
    'sysdash' || '3 1' => const [3, 1.5],
    'lgdash' || 'longdash' => const [8, 3],
    'dashdot' || 'sysdashdot' => const [4, 2, 1, 2],
    'lgdashdot' || 'longdashdot' => const [8, 3, 1, 3],
    _ => const [4, 3],
  };

  static final _connector = RegExp(r'^(straight|bent|curved)Connector\d$');

  /// A line, which has nothing to fill.
  bool get isOpen =>
      _connector.hasMatch(name) ||
      const {
        'line', 'arc', 'leftBrace', 'rightBrace', //
        'leftBracket', 'rightBracket',
      }.contains(name);

  double _part(int index, double usual) =>
      index < adjust.length ? adjust[index] : usual;

  Path path(Size size) {
    final path = _plain(size);
    if (!isFlippedX && !isFlippedY) return path;
    final flip =
        Matrix4.diagonal3Values(isFlippedX ? -1 : 1, isFlippedY ? -1 : 1, 1)
          ..setTranslationRaw(
            isFlippedX ? size.width : 0,
            isFlippedY ? size.height : 0,
            0,
          );
    return path.transform(flip.storage);
  }

  Path _plain(Size size) {
    final Size(width: w, height: h) = size;
    final box = Offset.zero & size;
    Path through(List<(double, double)> points) => Path()
      ..addPolygon([for (final (x, y) in points) Offset(x * w, y * h)], true);

    switch (name) {
      case 'line' || 'straightConnector1':
        return Path()..lineTo(w, h);
      case 'bentConnector2':
        return Path()
          ..lineTo(w, 0)
          ..lineTo(w, h);
      case 'bentConnector3' || 'bentConnector4' || 'bentConnector5':
        final x = w * _part(0, 0.5);
        return Path()
          ..lineTo(x, 0)
          ..lineTo(x, h)
          ..lineTo(w, h);
      case 'curvedConnector2':
        return Path()..cubicTo(w / 2, 0, w, h / 2, w, h);
      case 'curvedConnector3' || 'curvedConnector4' || 'curvedConnector5':
        final x = w * _part(0, 0.5);
        return Path()
          ..cubicTo(x / 2, 0, x, h / 4, x, h / 2)
          ..cubicTo(x, h * 3 / 4, (w + x) / 2, h, w, h);
      case 'arc':
        // In 1/60000 of a degree, where the others are parts.
        final start = _part(0, 162) / 0.6 * pi / 180;
        final end = _part(1, 0) / 0.6 * pi / 180;
        return Path()..addArc(box, start, (end - start) % (2 * pi));
      case 'leftBrace' || 'rightBrace':
        return _brace(size, isRight: name == 'rightBrace');
      case 'leftBracket' || 'rightBracket':
        final r = min(size.shortestSide * _part(0, 0.08333), h / 2);
        final (near, far) = name == 'leftBracket' ? (w, 0.0) : (0.0, w);
        return Path()
          ..moveTo(near, 0)
          ..quadraticBezierTo(far, 0, far, r)
          ..lineTo(far, h - r)
          ..quadraticBezierTo(far, h, near, h);
      case 'ellipse' || 'flowChartConnector':
        return Path()..addOval(box);
      case 'roundRect' || 'flowChartAlternateProcess':
        return _rounded(box, _part(0, 0.16667));
      case 'flowChartTerminator':
        return _rounded(box, 0.5);
      case 'triangle' || 'flowChartExtract':
        return through([(_part(0, 0.5), 0), (1, 1), (0, 1)]);
      case 'rtTriangle':
        return through([(0, 0), (1, 1), (0, 1)]);
      case 'diamond' || 'flowChartDecision':
        return through([(0.5, 0), (1, 0.5), (0.5, 1), (0, 0.5)]);
      case 'parallelogram' || 'flowChartInputOutput':
        final slope = _slope(size, 0.25);
        return through([(slope, 0), (1, 0), (1 - slope, 1), (0, 1)]);
      case 'trapezoid':
        final slope = _slope(size, 0.25);
        return through([(slope, 0), (1 - slope, 0), (1, 1), (0, 1)]);
      case 'hexagon' || 'flowChartPreparation':
        final slope = _slope(size, 0.25);
        return through([
          (slope, 0), (1 - slope, 0), (1, 0.5), //
          (1 - slope, 1), (slope, 1), (0, 0.5),
        ]);
      case 'homePlate':
        final head = 1 - _slope(size, 0.5);
        return through([(0, 0), (head, 0), (1, 0.5), (head, 1), (0, 1)]);
      case 'chevron':
        final head = _slope(size, 0.5);
        return through([
          (0, 0), (1 - head, 0), (1, 0.5), //
          (1 - head, 1), (0, 1), (head, 0.5),
        ]);
      case 'pentagon':
        return through(_star(5));
      case 'star4':
        return through(_star(4, inner: 0.38));
      case 'star5':
        return through(_star(5, inner: 0.38));
      case 'star6':
        return through(_star(6, inner: 0.58));
      case 'plus' || 'mathPlus':
        final side = _part(0, 0.25) * size.shortestSide;
        return Path()..addPolygon([
          for (final (x, y) in const [
            (0, 1), (0, 0), (1, 0), (1, -1), (2, -1), (2, 0), //
            (3, 0), (3, 1), (2, 1), (2, 2), (1, 2), (1, 1),
          ])
            Offset(
              const [0.0, 1.0, -1.0, 0.0][x] * side + (x > 1 ? w : 0),
              switch (y) {
                -1 => 0.0,
                0 => side,
                1 => h - side,
                _ => h,
              },
            ),
        ], true);
      case 'rightArrow' || 'leftArrow' || 'leftRightArrow':
        return _blockArrow(size, name);
      case 'downArrow' || 'upArrow' || 'upDownArrow':
        // Lies down, and is turned over the diagonal.
        final lying = switch (name) {
          'downArrow' => 'rightArrow',
          'upArrow' => 'leftArrow',
          _ => 'leftRightArrow',
        };
        final swap = Matrix4(
          0,
          1,
          0,
          0, //
          1,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
          0,
          0,
          0,
          1,
        );
        return _blockArrow(size.flipped, lying).transform(swap.storage);
      case 'wedgeRectCallout':
        return _callout(Path()..addRect(box), size);
      case 'wedgeRoundRectCallout':
        return _callout(_rounded(box, 0.16667), size);
      case 'wedgeEllipseCallout':
        return _callout(Path()..addOval(box), size);
      case 'own':
        final path = Path();
        for (final part in drawn) {
          part.addTo(path, size);
        }
        return path;
      default:
        return Path()..addRect(box);
    }
  }

  static Path _rounded(Rect box, double part) => Path()
    ..addRRect(
      RRect.fromRectAndRadius(
        box,
        Radius.circular(box.shortestSide * part.clamp(0, 0.5)),
      ),
    );

  /// Counted from the shorter side, as a part of the width.
  double _slope(Size size, double usual) => size.width == 0
      ? 0
      : (_part(0, usual) * size.shortestSide / size.width).clamp(0, 1);

  static List<(double, double)> _star(int points, {double? inner}) => [
    for (var i = 0; i < points; i++) ...[
      _around(i / points, 0.5),
      if (inner != null) _around((i + 0.5) / points, 0.5 * inner),
    ],
  ];

  static (double, double) _around(double turn, double radius) {
    final angle = turn * 2 * pi - pi / 2;
    return (0.5 + cos(angle) * radius, 0.5 + sin(angle) * radius);
  }

  Path _blockArrow(Size size, String name) {
    final Size(width: w, height: h) = size;
    final top = h * (1 - _part(0, 0.5).clamp(0, 1)) / 2;
    final isDouble = name == 'leftRightArrow';
    final head = min(_part(1, 0.5) * size.shortestSide, isDouble ? w / 2 : w);
    final points = [
      if (isDouble) ...[
        Offset(head, h),
        Offset(0, h / 2),
        Offset(head, 0),
        Offset(head, top),
      ] else ...[
        Offset(0, h - top),
        Offset(0, top),
      ],
      Offset(w - head, top),
      Offset(w - head, 0),
      Offset(w, h / 2),
      Offset(w - head, h),
      Offset(w - head, h - top),
      if (isDouble) Offset(head, h - top),
    ];
    return Path()..addPolygon([
      for (final point in points)
        name == 'leftArrow' ? Offset(w - point.dx, point.dy) : point,
    ], true);
  }

  Path _brace(Size size, {required bool isRight}) {
    final Size(width: w, height: h) = size;
    final middle = h * _part(1, 0.5);
    final r = min(
      size.shortestSide * _part(0, 0.08333),
      min(middle, h - middle) / 2,
    );
    final (near, far) = isRight ? (0.0, w) : (w, 0.0);
    return Path()
      ..moveTo(near, 0)
      ..quadraticBezierTo(w / 2, 0, w / 2, r)
      ..lineTo(w / 2, middle - r)
      ..quadraticBezierTo(w / 2, middle, far, middle)
      ..quadraticBezierTo(w / 2, middle, w / 2, middle + r)
      ..lineTo(w / 2, h - r)
      ..quadraticBezierTo(w / 2, h, near, h);
  }

  Path _callout(Path body, Size size) {
    final center = size.center(Offset.zero);
    final tip =
        center +
        Offset(size.width * _part(0, -0.20833), size.height * _part(1, 0.625));
    final way = tip - center;
    if (way.distance == 0) return body;
    final side =
        Offset(-way.dy, way.dx) / way.distance * size.shortestSide * 0.15;
    final wedge = Path()..addPolygon([center + side, tip, center - side], true);
    return Path.combine(PathOperation.union, body, wedge);
  }
}

/// Lines of a shape that somebody drew.
class DrawnPath {
  const DrawnPath(this.size, this.steps);

  factory DrawnPath.of(XmlElement path, XmlElement? extent) {
    double length(String name, String ofShape) =>
        (path.number(name) ?? extent?.number(ofShape) ?? 1).toDouble();
    double? value(XmlElement element, String name) =>
        double.tryParse(element.attribute(name) ?? '');
    final steps = <(String, List<double>)>[];
    for (final step in path.childElements) {
      final values = [
        if (step.name.local == 'arcTo')
          for (final name in const ['wR', 'hR', 'stAng', 'swAng'])
            value(step, name)
        else
          for (final point in step.childrenNamed('pt')) ...[
            value(point, 'x'),
            value(point, 'y'),
          ],
      ];
      // Places can also be worked out by formulas; that is rare.
      if (values.contains(null)) continue;
      steps.add((step.name.local, [...values.nonNulls]));
    }
    return DrawnPath(Size(length('w', 'cx'), length('h', 'cy')), steps);
  }

  final Size size;
  final List<(String, List<double>)> steps;

  void addTo(Path path, Size shown) {
    final x = size.width == 0 ? 1.0 : shown.width / size.width;
    final y = size.height == 0 ? 1.0 : shown.height / size.height;
    var at = Offset.zero;
    for (final (name, values) in steps) {
      switch ((name, values)) {
        case ('moveTo', [final a, final b]):
          path.moveTo((at = Offset(a * x, b * y)).dx, at.dy);
        case ('lnTo', [final a, final b]):
          path.lineTo((at = Offset(a * x, b * y)).dx, at.dy);
        case ('quadBezTo', [final a, final b, final c, final d]):
          at = Offset(c * x, d * y);
          path.quadraticBezierTo(a * x, b * y, at.dx, at.dy);
        case (
          'cubicBezTo',
          [final a, final b, final c, final d, final e, final f],
        ):
          at = Offset(e * x, f * y);
          path.cubicTo(a * x, b * y, c * x, d * y, at.dx, at.dy);
        case ('arcTo', [final wide, final high, final start, final sweep]):
          final from = start / 60000 * pi / 180;
          final by = sweep / 60000 * pi / 180;
          final radius = Offset(wide * x, high * y);
          Offset point(double angle) =>
              Offset(cos(angle) * radius.dx, sin(angle) * radius.dy);
          final center = at - point(from);
          final oval = Rect.fromCenter(
            center: center,
            width: radius.dx * 2,
            height: radius.dy * 2,
          );
          path.arcTo(oval, from, by, false);
          at = center + point(from + by);
        case ('close', _):
          path.close();
      }
    }
  }
}

/// Draws a shape as large as its child or its place.
class ShapePainter extends CustomPainter {
  const ShapePainter({
    required this.outline,
    required this.fill,
    required this.line,
    required this.lineWidth,
  });

  final ShapeOutline outline;
  final Color? fill;
  final Color? line;
  final double lineWidth;

  /// Arrows of thin lines would be too small to see.
  static double arrowLength(double lineWidth) => max(lineWidth, 2) * 3;

  @override
  void paint(Canvas canvas, Size size) {
    final path = outline.path(size);
    if (fill case final fill? when !outline.isOpen) {
      canvas.drawPath(path, Paint()..color = fill);
    }
    final color = line;
    if (color == null) return;
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = lineWidth;
    final (:startArrow, :endArrow) = (
      startArrow: outline.startArrow,
      endArrow: outline.endArrow,
    );
    if (startArrow == null && endArrow == null && outline.dash.isEmpty) {
      canvas.drawPath(path, pen);
      return;
    }
    final length = arrowLength(lineWidth);
    for (final part in path.computeMetrics()) {
      final hasRoom = !part.isClosed && part.length > length;
      final start = hasRoom ? startArrow : null;
      final end = hasRoom ? endArrow : null;
      // A filled arrow ends in a point that the line would cover.
      _drawLine(
        canvas,
        part.extractPath(
          start == null ? 0 : length / 2,
          part.length - (end == null ? 0 : length / 2),
        ),
        pen,
      );
      if (start != null) {
        final tip = part.getTangentForOffset(0)!;
        _drawArrow(canvas, start, tip.position, -tip.vector, pen);
      }
      if (end != null) {
        final tip = part.getTangentForOffset(part.length)!;
        _drawArrow(canvas, end, tip.position, tip.vector, pen);
      }
    }
  }

  void _drawLine(Canvas canvas, Path path, Paint pen) {
    if (outline.dash.isEmpty) return canvas.drawPath(path, pen);
    final width = max(lineWidth, 0.5);
    for (final part in path.computeMetrics()) {
      var at = 0.0;
      for (var i = 0; at < part.length; i++) {
        final length = outline.dash[i % outline.dash.length] * width;
        if (i.isEven) canvas.drawPath(part.extractPath(at, at + length), pen);
        at += length;
      }
    }
  }

  void _drawArrow(
    Canvas canvas,
    String kind,
    Offset tip,
    Offset way,
    Paint pen,
  ) {
    final length = arrowLength(lineWidth);
    final back = tip - way * length;
    final side = Offset(-way.dy, way.dx) * length / 2;
    final fill = Paint()..color = pen.color;
    switch (kind) {
      case 'oval':
        canvas.drawCircle(tip, length / 2, fill);
      case 'arrow' || 'open':
        canvas
          ..drawLine(tip, back + side, pen)
          ..drawLine(tip, back - side, pen)
          ..drawLine(tip, tip - way * length / 2, pen);
      case 'diamond':
        final half = way * length / 2;
        canvas.drawPath(
          Path()..addPolygon([
            tip + half,
            tip + side,
            tip - half,
            tip - side,
          ], true),
          fill,
        );
      default:
        canvas.drawPath(
          Path()..addPolygon([tip, back + side, back - side], true),
          fill,
        );
    }
  }

  @override
  bool shouldRepaint(ShapePainter old) =>
      old.outline != outline ||
      old.fill != fill ||
      old.line != line ||
      old.lineWidth != lineWidth;
}

/// A picture cut to the form of a shape, under its line.
class ShapeImage extends StatelessWidget {
  const ShapeImage(this.bytes, {super.key, required this.outline, this.child});

  final Uint8List bytes;
  final ShapeOutline outline;
  final Widget? child;

  @override
  Widget build(BuildContext context) => ClipPath(
    clipper: _OutlineClipper(outline),
    child: DecoratedBox(
      decoration: BoxDecoration(
        image: DecorationImage(
          image: MemoryImage(bytes),
          fit: BoxFit.fill,
          onError: (_, _) {},
        ),
      ),
      child: child,
    ),
  );
}

class _OutlineClipper extends CustomClipper<Path> {
  const _OutlineClipper(this.outline);

  final ShapeOutline outline;

  @override
  Path getClip(Size size) => outline.path(size);

  @override
  bool shouldReclip(_OutlineClipper old) => old.outline != outline;
}
