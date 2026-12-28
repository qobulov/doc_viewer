import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:path_provider/path_provider.dart';

import 'mark.dart';

/// A signature as the user drew it, cut to its own edges.
class Signature {
  const Signature({required this.lines, required this.size});

  /// Null when nothing was drawn.
  static Signature? fromDrawing(List<List<Offset>> drawing) {
    final points = [for (final line in drawing) ...line];
    if (points.isEmpty) return null;
    var edges = Rect.fromPoints(points.first, points.first);
    for (final point in points) {
      edges = edges.expandToInclude(Rect.fromPoints(point, point));
    }
    edges = edges.inflate(penWidth);
    return Signature(
      lines: [
        for (final line in drawing)
          [for (final point in smoothLine(line)) point - edges.topLeft],
      ],
      size: edges.size,
    );
  }

  static const penWidth = 4.0;

  final List<List<Offset>> lines;
  final Size size;

  /// The signature drawn into [box], which has the same proportions.
  Mark toMark(int pageNumber, Rect box, Color color) {
    final scale = box.width / size.width;
    return Mark(
      pageNumber: pageNumber,
      shapes: [
        for (final line in lines)
          [for (final point in line) box.topLeft + point * scale],
      ],
      color: color,
      lineWidth: penWidth * scale,
    );
  }
}

/// Remembers one signature in the private storage of the app.
class SignatureStore {
  const SignatureStore({this._parent = getApplicationSupportDirectory});

  final Future<Directory> Function() _parent;

  Future<File> _file() async =>
      File('${(await _parent()).path}/signature.json');

  Future<Signature?> load() async {
    try {
      final json = jsonDecode(await (await _file()).readAsString()) as Map;
      return Signature(
        lines: [
          for (final line in json['lines'] as List)
            [
              for (var i = 0; i < (line as List).length; i += 2)
                Offset(_number(line[i]), _number(line[i + 1])),
            ],
        ],
        size: Size(_number(json['width']), _number(json['height'])),
      );
    } on FileSystemException {
      return null; // Not drawn yet.
    } on FormatException {
      return null; // Damaged: the user draws it again.
    }
  }

  Future<void> delete() async {
    final file = await _file();
    if (await file.exists()) await file.delete();
  }

  static double _number(Object? value) => (value! as num).toDouble();

  Future<void> save(Signature signature) async {
    final json = {
      'width': signature.size.width,
      'height': signature.size.height,
      'lines': [
        for (final line in signature.lines)
          [
            for (final point in line) ...[point.dx, point.dy],
          ],
      ],
    };
    await (await _file()).writeAsString(jsonEncode(json));
  }
}
