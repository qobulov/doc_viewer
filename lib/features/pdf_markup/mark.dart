import 'dart:ui';

import 'package:pdfrx/pdfrx.dart';

import 'pdf_writer.dart';

/// Something the user has put on a page.
///
/// The points are in page units (1/72 inch) from the top left corner of the
/// page as it is shown, so they do not depend on the zoom.
class Mark {
  Mark({
    required this.pageNumber,
    required this.shapes,
    required this.color,
    this.lineWidth,
    this.isHighlight = false,
  });

  final int pageNumber;
  final List<List<Offset>> shapes;
  final Color color;

  /// Null when the shapes are filled.
  final double? lineWidth;
  final bool isHighlight;

  late final _path = _buildPath();
  late final _paint = Paint()
    ..color = color
    ..blendMode = isHighlight ? BlendMode.multiply : BlendMode.srcOver
    ..style = lineWidth == null ? PaintingStyle.fill : PaintingStyle.stroke
    ..strokeWidth = lineWidth ?? 0
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  Path _buildPath() {
    final path = Path();
    for (final shape in shapes) {
      path.addPolygon(shape, lineWidth == null);
    }
    return path;
  }

  void paint(Canvas canvas) => canvas.drawPath(_path, _paint);

  List<PdfPath> toPdfPaths(PdfPage page) => [
    for (final shape in shapes)
      PdfPath(
        pageNumber: pageNumber,
        points: [for (final point in shape) point.toPdfPoint(page: page)],
        color: color.toARGB32(),
        lineWidth: lineWidth,
        isHighlight: isHighlight,
      ),
  ];
}

List<Offset> cornersOf(Rect rect) => [
  rect.topLeft,
  rect.topRight,
  rect.bottomRight,
  rect.bottomLeft,
];

/// Rounds the corners that a fast finger leaves. A tap becomes a dot.
List<Offset> smoothLine(List<Offset> points) {
  if (points.length == 1) return [points[0], points[0].translate(0.1, 0)];
  var line = points;
  for (var round = 0; round < 2 && line.length > 2; round++) {
    line = [
      line.first,
      for (var i = 0; i < line.length - 1; i++) ...[
        Offset.lerp(line[i], line[i + 1], 0.25)!,
        Offset.lerp(line[i], line[i + 1], 0.75)!,
      ],
      line.last,
    ];
  }
  return line;
}

/// The lines of text between two points, given a box for each character in
/// reading order. Empty when the finger did not start on text.
List<Rect> textBetween(List<Rect> characters, Offset from, Offset to) {
  final first = _nearest(characters, from);
  if (first == null || _distance(characters[first], from) > 12) return [];
  final last = _nearest(characters, to)!;
  final range = first <= last
      ? characters.sublist(first, last + 1)
      : characters.sublist(last, first + 1);
  return _joinLines(range.where(_isVisible));
}

bool _isVisible(Rect box) => box.width > 0 && box.height > 0;

List<Rect> _joinLines(Iterable<Rect> characters) {
  final lines = <Rect>[];
  for (final box in characters) {
    final line = lines.lastOrNull;
    final continues =
        line != null &&
        box.center.dy > line.top &&
        box.center.dy < line.bottom &&
        // A wide gap is the space between two columns.
        (box.left - line.right).abs() < line.height * 2;
    continues ? lines.last = line.expandToInclude(box) : lines.add(box);
  }
  return lines;
}

int? _nearest(List<Rect> boxes, Offset point) {
  int? nearest;
  var shortest = double.infinity;
  for (var i = 0; i < boxes.length; i++) {
    if (!_isVisible(boxes[i])) continue;
    final distance = _distance(boxes[i], point);
    if (distance < shortest) {
      shortest = distance;
      nearest = i;
    }
  }
  return nearest;
}

/// Up and down counts more, so that the finger stays on its line.
double _distance(Rect box, Offset point) {
  final dx = point.dx - point.dx.clamp(box.left, box.right);
  final dy = point.dy - point.dy.clamp(box.top, box.bottom);
  return Offset(dx, dy * 3).distance;
}
