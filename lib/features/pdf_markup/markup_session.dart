import 'dart:async';
import 'dart:math';
import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'mark.dart';
import 'signature.dart';

enum MarkupTool {
  marker([Color(0xFFFFEB3B), Color(0xFFA5F2A8), Color(0xFFFFB3D1)]),
  pen([Color(0xFF1A3FBF), Color(0xFF000000), Color(0xFFD32F2F)]);

  const MarkupTool(this.colors);

  final List<Color> colors;
}

/// A signature that can still be moved.
class PlacedSignature {
  const PlacedSignature(this.signature, this.pageNumber, this.box);

  final Signature signature;
  final int pageNumber;
  final Rect box;
}

/// The marks of one document, from the first one until they are saved.
class MarkupSession extends ChangeNotifier {
  MarkupSession({required this._loadCharacters});

  static const _penWidth = 2.0;
  static const _markerWidth = 14.0;

  /// The box of each character on a page, in the units of [Mark].
  final Future<List<Rect>> Function(int pageNumber) _loadCharacters;
  final _characters = <int, List<Rect>>{};

  final _marks = <Mark>[];
  List<Offset> _line = [];
  int _linePage = 0;
  bool _isDisposed = false;

  MarkupTool get tool => _tool;
  MarkupTool _tool = MarkupTool.marker;

  Color get color => _colors[_tool]!;
  final _colors = {for (final tool in MarkupTool.values) tool: tool.colors[0]};

  PlacedSignature? get placed => _placed;
  PlacedSignature? _placed;

  bool get isEmpty => _marks.isEmpty && _placed == null;

  /// Finished marks and the one being drawn.
  List<Mark> get marks => [
    ..._marks,
    if (_line.isNotEmpty) _markOf(_line, _linePage),
    if (_placed case final placed?) _signatureMark(placed),
  ];

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }

  void _changed() {
    if (!_isDisposed) notifyListeners();
  }

  void selectTool(MarkupTool tool) {
    fixSignature();
    _tool = tool;
    _changed();
  }

  void selectColor(Color color) {
    _colors[_tool] = color;
    _changed();
  }

  void undo() {
    if (_placed != null) {
      _placed = null;
    } else if (_marks.isNotEmpty) {
      _marks.removeLast();
    }
    _changed();
  }

  // --- Marker and pen ---

  void startLine(int pageNumber, Offset point) {
    fixSignature();
    _linePage = pageNumber;
    _line = [point];
    if (_tool == MarkupTool.marker) unawaited(_readText(pageNumber));
    _changed();
  }

  void extendLine(Offset point) {
    if (_line.isEmpty || (point - _line.last).distance < 0.5) return;
    _line.add(point);
    _changed();
  }

  void cancelLine() {
    _line = [];
    _changed();
  }

  Future<void> endLine() async {
    final line = _line;
    final page = _linePage;
    if (line.isEmpty) return;
    if (_tool == MarkupTool.marker) await _readText(page);
    _marks.add(_markOf(line, page));
    // The next line may have been started while the text was read.
    if (identical(line, _line)) _line = [];
    _changed();
  }

  Future<void> _readText(int page) async {
    if (_characters.containsKey(page)) return;
    try {
      _characters[page] = await _loadCharacters(page);
    } catch (_) {
      _characters[page] = const []; // Marked by hand, as on a scanned page.
    }
    _changed();
  }

  Mark _markOf(List<Offset> line, int page) {
    if (_tool == MarkupTool.pen) {
      return Mark(
        pageNumber: page,
        shapes: [smoothLine(line)],
        color: color,
        lineWidth: _penWidth,
      );
    }
    final text = textBetween(
      _characters[page] ?? const [],
      line.first,
      line.last,
    );
    return Mark(
      pageNumber: page,
      shapes: text.isEmpty
          ? [smoothLine(line)]
          : [for (final row in text) cornersOf(row.inflate(1))],
      color: color,
      lineWidth: text.isEmpty ? _markerWidth : null,
      isHighlight: true,
    );
  }

  // --- Signature ---

  Mark _signatureMark(PlacedSignature placed) =>
      placed.signature.toMark(placed.pageNumber, placed.box, _signatureColor);

  Color get _signatureColor => _colors[MarkupTool.pen]!;

  /// Puts [signature] in the middle of [visible], the part of the page on the
  /// screen.
  void placeSignature(Signature signature, int pageNumber, Rect visible) {
    fixSignature();
    final width = min(
      min(150.0, visible.width * 0.6),
      visible.height * 0.6 * signature.size.aspectRatio,
    );
    _placed = PlacedSignature(
      signature,
      pageNumber,
      Rect.fromCenter(
        center: visible.center,
        width: width,
        height: width / signature.size.aspectRatio,
      ),
    );
    _tool = MarkupTool.pen;
    _changed();
  }

  void moveSignature(Offset distance, Size page) {
    final placed = _placed;
    if (placed == null) return;
    final box = placed.box;
    final left = clampDouble(
      box.left + distance.dx,
      0,
      max(0.0, page.width - box.width),
    );
    final top = clampDouble(
      box.top + distance.dy,
      0,
      max(0.0, page.height - box.height),
    );
    _setBox(placed, Offset(left, top) & box.size);
  }

  void resizeSignature(double wider, Size page) {
    final placed = _placed;
    if (placed == null) return;
    final box = placed.box;
    final aspectRatio = placed.signature.size.aspectRatio;
    final widest = min(
      page.width - box.left,
      (page.height - box.top) * aspectRatio,
    );
    final width = clampDouble(box.width + wider, min(30, widest), widest);
    _setBox(placed, box.topLeft & Size(width, width / aspectRatio));
  }

  void _setBox(PlacedSignature placed, Rect box) {
    _placed = PlacedSignature(placed.signature, placed.pageNumber, box);
    _changed();
  }

  /// The signature becomes a mark like the others.
  void fixSignature() {
    final placed = _placed;
    if (placed == null) return;
    _marks.add(_signatureMark(placed));
    _placed = null;
    _changed();
  }
}
