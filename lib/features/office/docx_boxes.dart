import 'dart:math';

import 'package:flutter/painting.dart';
import 'package:xml/xml.dart';

import 'office_package.dart';
import 'shape_outline.dart';
import 'styled_text.dart';
import 'theme_colors.dart';

/// How a text box or another shape of a page looks. All sizes are in points.
class BoxLook {
  const BoxLook({
    this.fill,
    this.line,
    this.lineWidth = 0.75,
    this.outline = const ShapeOutline('rect'),
    this.angle = 0,
    this.padding = _usualPadding,
    this.vertical = -1,
  });

  static const _usualPadding = EdgeInsets.symmetric(
    horizontal: 7.2,
    vertical: 3.6,
  );

  final Color? fill;
  final Color? line;
  final double lineWidth;
  final ShapeOutline outline;

  /// In radians.
  final double angle;
  final EdgeInsets padding;

  /// -1 at the top, 0 in the middle, 1 at the bottom.
  final double vertical;
}

/// A shape of a page, before its text is read. The place is counted from the
/// left edge of the text and the top of the paragraph.
class PlacedBox {
  const PlacedBox(
    this.place,
    this.look, {
    this.content,
    this.picture,
    this.level = 0,
  });

  final Rect place;
  final BoxLook look;

  /// The text.
  final XmlElement? content;

  /// The id of a picture.
  final String? picture;

  /// Those with a higher one cover the others.
  final int level;

  PlacedBox movedDown(double by) => PlacedBox(
    place.translate(0, by),
    look,
    content: content,
    picture: picture,
    level: level,
  );

  /// All that is drawn.
  Rect get bounds {
    final (across, down) = (cos(look.angle).abs(), sin(look.angle).abs());
    final turned = Rect.fromCenter(
      center: place.center,
      width: place.width * across + place.height * down,
      height: place.width * down + place.height * across,
    );
    // Arrows are wider than their line, which itself can have no height.
    return look.outline.isOpen
        ? turned.inflate(ShapePainter.arrowLength(look.lineWidth) / 2)
        : turned;
  }
}

/// Leaves out what only makes sense around or beside the text of a whole page,
/// such as a frame: it would be a page of its own here.
List<PlacedBox> withoutPageFrames(List<PlacedBox> boxes) => [
  for (final box in boxes)
    if (box.content != null ||
        box.picture != null ||
        box.place.height < 240 ||
        _heightOf(boxes.where((other) => other != box)) > box.place.height / 2)
      box,
];

double _heightOf(Iterable<PlacedBox> boxes) => boxes.isEmpty
    ? 0
    : boxes
          .map((box) => box.bounds)
          .reduce((a, b) => a.expandToInclude(b))
          .height;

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

/// Finds the text boxes, lines, arrows and other shapes of a paragraph, and the
/// pictures beside them.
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
      if (drawing.child('docPr')?.attribute('hidden') == '1') continue;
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
    // Pictures alone are shown in the text.
    return boxes.every((box) => box.picture != null) ? const [] : boxes;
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
    final data = drawing.path(['graphic', 'graphicData']);
    return [
      for (final element in data?.childElements ?? const <XmlElement>[])
        ..._read(element, place, level),
    ];
  }

  List<PlacedBox> _read(XmlElement element, Rect place, int level) =>
      switch (element.name.local) {
        'wsp' => [?_shape(element, place, level)],
        'pic' => [?_picture(element, place, level)],
        'wgp' || 'grpSp' || 'wpc' => _inGroup(element, place, level),
        _ => const [],
      };

  List<PlacedBox> _inGroup(XmlElement group, Rect place, int level) {
    final transform = group.path(['grpSpPr', 'xfrm']);
    final inner =
        _rect(transform, 'chOff', 'chExt') ?? (Offset.zero & place.size);
    if (inner.isEmpty) return const [];
    final x = place.width / inner.width;
    final y = place.height / inner.height;
    return [
      for (final element in group.childElements)
        if (_rect(
              element.path(['spPr', 'xfrm']) ??
                  element.path(['grpSpPr', 'xfrm']),
            )
            case final box?)
          ..._read(
            element,
            Rect.fromLTWH(
              place.left + (box.left - inner.left) * x,
              place.top + (box.top - inner.top) * y,
              box.width * x,
              box.height * y,
            ),
            level,
          ),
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

  static double _angle(XmlElement? properties) =>
      (properties?.child('xfrm')?.number('rot') ?? 0) / 60000 * pi / 180;

  PlacedBox? _picture(XmlElement element, Rect place, int level) {
    final id = element.path(['blipFill', 'blip'])?.attribute('embed');
    if (id == null) return null;
    final properties = element.child('spPr');
    final line = properties?.child('ln');
    return PlacedBox(
      place,
      BoxLook(
        line: _colors.fill(line),
        lineWidth: line?.number('w') == null ? 0.75 : _length(line, 'w'),
        outline: ShapeOutline.of(properties),
        angle: _angle(properties),
      ),
      picture: id,
      level: level,
    );
  }

  PlacedBox? _shape(XmlElement shape, Rect place, int level) {
    final content = shape.path(['txbx', 'txbxContent']);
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
    final look = BoxLook(
      fill: properties?.child('noFill') != null
          ? null
          : _colors.fill(properties) ?? styled('fillRef'),
      line: line?.child('noFill') != null
          ? null
          : _colors.fill(line) ?? styled('lnRef'),
      lineWidth: line?.number('w') == null ? 0.75 : _length(line, 'w'),
      outline: ShapeOutline.of(
        properties,
        usual: shape.child('cNvCnPr') == null ? 'rect' : 'line',
      ),
      angle: _angle(properties),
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
    final picture = properties?.path(['blipFill', 'blip'])?.attribute('embed');
    if (content == null &&
        picture == null &&
        look.fill == null &&
        look.line == null) {
      return null;
    }
    return PlacedBox(
      place,
      look,
      content: content,
      picture: picture,
      level: level,
    );
  }

  // --- As written before Word 2010 ---

  Iterable<PlacedBox> _oldBoxes(XmlElement picture) sync* {
    for (final shape in picture.childElements) {
      final content = shape.path(['textbox', 'txbxContent']);
      final outline = _oldOutline(shape, hasText: content != null);
      if (outline == null) continue;
      if (_isOn(shape.attribute('hr'))) {
        yield PlacedBox(
          Rect.fromLTWH(0, 0, _text.width, 0),
          BoxLook(
            line:
                _oldColor(shape.attribute('fillcolor')) ??
                const Color(0xFFA0A0A0),
            outline: const ShapeOutline('line'),
          ),
        );
        continue;
      }
      final style = {
        for (final part in (shape.attribute('style') ?? '').split(';'))
          if (part.split(':') case [final name, final value])
            name.trim(): value.trim(),
      };
      final byPage = style['mso-position-horizontal-relative'] == 'page';
      final downByPage = style['mso-position-vertical-relative'] == 'page';
      var place =
          Offset(
            _measure(style['margin-left']) - (byPage ? _left : 0),
            _measure(style['margin-top']) - (downByPage ? _top : 0),
          ) &
          Size(_measure(style['width']), _measure(style['height']));
      var flip = style['flip'] ?? '';
      if (shape.name.local == 'line') {
        final start = _point(shape.attribute('from'));
        final end = _point(shape.attribute('to'));
        place = Rect.fromPoints(
          start,
          end,
        ).shift(Offset(byPage ? -_left : 0, downByPage ? -_top : 0));
        if (end.dx < start.dx) flip += 'x';
        if (end.dy < start.dy) flip += 'y';
      }
      if (place.width <= 0 && place.height <= 0) continue;
      final stroke = shape.child('stroke');
      yield PlacedBox(
        place,
        BoxLook(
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
          outline: ShapeOutline(
            outline,
            isFlippedX: flip.contains('x'),
            isFlippedY: flip.contains('y'),
            startArrow: _oldArrow(stroke?.attribute('startarrow')),
            endArrow: _oldArrow(stroke?.attribute('endarrow')),
            dash: ShapeOutline.dashNamed(stroke?.attribute('dashstyle')),
          ),
          angle: (double.tryParse(style['rotation'] ?? '') ?? 0) * pi / 180,
        ),
        content: content,
        level: int.tryParse(style['z-index'] ?? '') ?? 0,
      );
    }
  }

  /// Null for what is not known, such as a picture.
  static String? _oldOutline(XmlElement shape, {required bool hasText}) {
    final kind = shape.attribute('type')?.split('_t').last;
    return switch (shape.name.local) {
      'line' => 'line',
      'oval' => 'ellipse',
      'roundrect' => 'roundRect',
      'rect' => 'rect',
      'shape' => switch (kind) {
        '32' => 'line',
        '34' => 'bentConnector3',
        '38' => 'curvedConnector3',
        '4' => 'diamond',
        '5' => 'triangle',
        '13' => 'rightArrow',
        '66' => 'leftArrow',
        '67' => 'downArrow',
        '68' => 'upArrow',
        '69' => 'leftRightArrow',
        '70' => 'upDownArrow',
        _ => hasText ? 'rect' : null,
      },
      _ => null,
    };
  }

  static String? _oldArrow(String? name) => name == 'none' ? null : name;

  /// "12pt,30pt".
  static Offset _point(String? text) => switch (text?.split(',')) {
    [final x, final y] => Offset(_measure(x.trim()), _measure(y.trim())),
    _ => Offset.zero,
  };

  static bool _isOn(String? value) => value == 't' || value == 'true';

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
