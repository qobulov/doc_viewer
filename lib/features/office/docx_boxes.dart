import 'package:flutter/painting.dart';
import 'package:xml/xml.dart';

import 'office_package.dart';
import 'styled_text.dart';
import 'theme_colors.dart';

/// A text box of a page, before its text is read. All sizes are in points; the
/// place is counted from the left edge of the text and the top of the paragraph.
class PlacedBox {
  const PlacedBox({
    required this.place,
    required this.content,
    this.level = 0,
    this.fill,
    this.line,
    this.lineWidth = 0.75,
    this.outline = 'rect',
    this.padding = _usualPadding,
    this.vertical = -1,
  });

  static const _usualPadding = EdgeInsets.symmetric(
    horizontal: 7.2,
    vertical: 3.6,
  );

  final Rect place;
  final XmlElement content;

  /// Those with a higher one cover the others.
  final int level;
  final Color? fill;
  final Color? line;
  final double lineWidth;

  /// "rect", "ellipse", "roundRect" and others.
  final String outline;
  final EdgeInsets padding;

  /// -1 at the top, 0 in the middle, 1 at the bottom.
  final double vertical;

  PlacedBox movedDown(double by) => PlacedBox(
    place: place.translate(0, by),
    content: content,
    level: level,
    fill: fill,
    line: line,
    lineWidth: lineWidth,
    outline: outline,
    padding: padding,
    vertical: vertical,
  );
}

/// The elements with this name that belong to [parent] itself: not those in the
/// text of its boxes, nor what is there for old programs.
Iterable<XmlElement> ownElements(XmlElement parent, Set<String> names) sync* {
  for (final element in parent.childElements) {
    final name = element.name.local;
    if (names.contains(name)) yield element;
    if (name == 'txbxContent') continue;
    if (name == 'AlternateContent') {
      final best = element.child('Choice') ?? element.child('Fallback');
      if (best != null) yield* ownElements(best, names);
    } else {
      yield* ownElements(element, names);
    }
  }
}

/// Finds the text boxes of a paragraph.
class DocxBoxes {
  DocxBoxes(this._colors, XmlElement? section) {
    final size = section?.child('pgSz');
    final margins = section?.child('pgMar');
    double points(XmlElement? of, String name, int usual) =>
        (of?.number(name) ?? usual) / 20;
    _left = points(margins, 'left', 1417);
    _top = points(margins, 'top', 1417);
    _page = Size(points(size, 'w', 11906), points(size, 'h', 16838));
    _text = Size(
      _page.width - _left - points(margins, 'right', 1417),
      _page.height - _top - points(margins, 'bottom', 1417),
    );
  }

  final ThemeColors _colors;
  late final double _left;
  late final double _top;
  late final Size _page;
  late final Size _text;

  /// Of the text on the page.
  double get textWidth => _text.width;

  List<PlacedBox> of(XmlElement paragraph) {
    final boxes = <PlacedBox>[];
    // Those in the line stand beside each other.
    var inLine = 0.0;
    for (final element in ownElements(paragraph, const {'drawing', 'pict'})) {
      if (element.name.local == 'pict') {
        boxes.addAll(_oldBoxes(element));
        continue;
      }
      final drawing = element.childElements.firstOrNull;
      if (drawing == null) continue;
      final extent = drawing.child('extent');
      final size = Size(_length(extent, 'cx'), _length(extent, 'cy'));
      final isInLine = drawing.name.local == 'inline';
      final place = isInLine
          ? Offset(inLine, 0) & size
          : _placeOf(drawing, size);
      final found = _boxesIn(drawing, place);
      if (found.isEmpty) continue;
      if (isInLine) inLine += size.width;
      boxes.addAll(found);
    }
    return boxes;
  }

  static double _length(XmlElement? element, String name) =>
      (element?.number(name) ?? 0) / 12700;

  Rect _placeOf(XmlElement drawing, Size size) {
    final across = drawing.child('positionH');
    final down = drawing.child('positionV');
    double at(XmlElement? position, double start, double all, double own) {
      final offset = int.tryParse(
        position?.child('posOffset')?.innerText.trim() ?? '',
      );
      if (offset != null) return start + offset / 12700;
      return start +
          switch (position?.child('align')?.innerText.trim()) {
            'center' => (all - own) / 2,
            'right' || 'bottom' || 'outside' => all - own,
            _ => 0,
          };
    }

    final byPage = across?.attribute('relativeFrom') == 'page';
    final downByPage = down?.attribute('relativeFrom') == 'page';
    return Offset(
          at(
            across,
            byPage ? -_left : 0,
            byPage ? _page.width : _text.width,
            size.width,
          ),
          at(
            down,
            downByPage ? -_top : 0,
            downByPage ? _page.height : _text.height,
            size.height,
          ),
        ) &
        size;
  }

  List<PlacedBox> _boxesIn(XmlElement drawing, Rect place) {
    final level = drawing.attribute('behindDoc') == '1'
        ? -1
        : drawing.number('relativeHeight') ?? 0;
    final group = ownElements(drawing, const {'wgp'}).firstOrNull;
    if (group != null) return _inGroup(group, place, level);
    return [
      for (final shape in ownElements(drawing, const {'wsp'}))
        ?_box(shape, place, level),
    ];
  }

  List<PlacedBox> _inGroup(XmlElement group, Rect place, int level) {
    final transform = group.path(['grpSpPr', 'xfrm']);
    final inner =
        _rect(transform, 'chOff', 'chExt') ?? (Offset.zero & place.size);
    if (inner.isEmpty) return const [];
    final x = place.width / inner.width;
    final y = place.height / inner.height;
    Rect outside(Rect box) => Rect.fromLTWH(
      place.left + (box.left - inner.left) * x,
      place.top + (box.top - inner.top) * y,
      box.width * x,
      box.height * y,
    );
    return [
      for (final element in group.childElements)
        ...switch (element.name.local) {
          'wsp' => switch (_rect(element.path(['spPr', 'xfrm']))) {
            final box? => [?_box(element, outside(box), level)],
            null => const <PlacedBox>[],
          },
          'grpSp' => switch (_rect(element.path(['grpSpPr', 'xfrm']))) {
            final box? => _inGroup(element, outside(box), level),
            null => const <PlacedBox>[],
          },
          _ => const <PlacedBox>[],
        },
    ];
  }

  static Rect? _rect(
    XmlElement? transform, [
    String at = 'off',
    String of = 'ext',
  ]) {
    final offset = transform?.child(at);
    final extent = transform?.child(of);
    if (offset == null || extent == null) return null;
    return Offset(_length(offset, 'x'), _length(offset, 'y')) &
        Size(_length(extent, 'cx'), _length(extent, 'cy'));
  }

  PlacedBox? _box(XmlElement shape, Rect place, int level) {
    final content = shape.path(['txbx', 'txbxContent']);
    if (content == null) return null;
    final properties = shape.child('spPr');
    final line = properties?.child('ln');
    final body = shape.child('bodyPr');
    Color? styled(String name) {
      final reference = shape.path(['style', name]);
      return reference?.attribute('idx') == '0'
          ? null
          : _colors.inside(reference);
    }

    double inset(String name, double usual) =>
        body?.number(name) == null ? usual : _length(body, name);
    return PlacedBox(
      place: place,
      content: content,
      level: level,
      fill: properties?.child('noFill') != null
          ? null
          : _colors.fill(properties) ?? styled('fillRef'),
      line: line?.child('noFill') != null
          ? null
          : _colors.fill(line) ?? styled('lnRef'),
      lineWidth: line?.number('w') == null ? 0.75 : _length(line, 'w'),
      outline: properties?.child('prstGeom')?.attribute('prst') ?? 'rect',
      padding: EdgeInsets.fromLTRB(
        inset('lIns', 7.2),
        inset('tIns', 3.6),
        inset('rIns', 7.2),
        inset('bIns', 3.6),
      ),
      vertical: switch (body?.attribute('anchor')) {
        'ctr' => 0,
        'b' => 1,
        _ => -1,
      },
    );
  }

  // --- As written before Word 2010 ---

  Iterable<PlacedBox> _oldBoxes(XmlElement picture) sync* {
    for (final shape in picture.childElements) {
      final content = shape.path(['textbox', 'txbxContent']);
      if (content == null) continue;
      final style = {
        for (final part in (shape.attribute('style') ?? '').split(';'))
          if (part.split(':') case [final name, final value])
            name.trim(): value.trim(),
      };
      final size = Size(_measure(style['width']), _measure(style['height']));
      if (size.isEmpty) continue;
      final byPage = style['mso-position-horizontal-relative'] == 'page';
      final downByPage = style['mso-position-vertical-relative'] == 'page';
      yield PlacedBox(
        place:
            Offset(
              _measure(style['margin-left']) - (byPage ? _left : 0),
              _measure(style['margin-top']) - (downByPage ? _top : 0),
            ) &
            size,
        content: content,
        level: int.tryParse(style['z-index'] ?? '') ?? 0,
        fill: _isOff(shape.attribute('filled'))
            ? null
            : _oldColor(shape.attribute('fillcolor')) ??
                  const Color(0xFFFFFFFF),
        line: _isOff(shape.attribute('stroked'))
            ? null
            : _oldColor(shape.attribute('strokecolor')) ??
                  const Color(0xFF000000),
        lineWidth: switch (shape.attribute('strokeweight')) {
          null => 0.75,
          final weight => _measure(weight),
        },
        outline: switch (shape.name.local) {
          'oval' => 'ellipse',
          'roundrect' => 'roundRect',
          _ => 'rect',
        },
      );
    }
  }

  static bool _isOff(String? value) => value == 'f' || value == 'false';

  /// "12pt", "1.5in" and the like, in points.
  static double _measure(String? text) {
    final match = RegExp(r'^(-?[\d.]+)\s*([a-z]*)').firstMatch(text ?? '');
    final value = double.tryParse(match?[1] ?? '') ?? 0;
    return value *
        switch (match?[2]) {
          'in' => 72,
          'cm' => 72 / 2.54,
          'mm' => 72 / 25.4,
          'px' => 0.75,
          _ => 1,
        };
  }

  /// "#ff0000 [3204]" or a name.
  static Color? _oldColor(String? text) {
    final name = text?.split(' ').first ?? '';
    if (!name.startsWith('#')) return namedColors[name];
    final hex = name.substring(1);
    // "#f00" is short for "#ff0000".
    return parseHexColor(
      hex.length == 3
          ? [for (final sign in hex.split('')) sign * 2].join()
          : hex,
    );
  }
}
