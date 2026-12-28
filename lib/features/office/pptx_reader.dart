import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:xml/xml.dart';

import 'office_package.dart';
import 'paragraph_text.dart';
import 'theme_colors.dart';
import 'styled_text.dart';

/// All sizes are in points.
class Slide {
  const Slide(this.size, this.background, this.backgroundImage, this.shapes);

  final Size size;
  final Color background;
  final Uint8List? backgroundImage;
  final List<SlideShape> shapes;
}

/// What is there in place of a shape that cannot be drawn.
enum ShapeNote { picture, chart }

class SlideShape {
  const SlideShape({
    required this.box,
    this.angle = 0,
    this.fill,
    this.line,
    this.lineWidth = 1,
    this.outline = 'rect',
    this.image,
    this.text = const SlideText([]),
    this.rows = const [],
    this.columnWidths = const [],
    this.note,
  });

  final Rect box;

  /// In radians.
  final double angle;
  final Color? fill;
  final Color? line;
  final double lineWidth;

  /// The name of the shape: "rect", "ellipse", "roundRect", "line" and others.
  final String outline;
  final Uint8List? image;
  final SlideText text;

  /// The cells of a table.
  final List<SlideRow> rows;
  final List<double> columnWidths;

  /// Shown in place of something that cannot be drawn, such as a chart.
  final ShapeNote? note;
}

class SlideRow {
  const SlideRow(this.height, this.cells);

  /// The least height; more text makes it higher.
  final double height;
  final List<SlideCell> cells;
}

class SlideCell {
  const SlideCell(this.text, this.fill, this.span);

  final SlideText text;
  final Color? fill;
  final int span;
}

class SlideText {
  const SlideText(
    this.paragraphs, {
    this.padding = EdgeInsets.zero,
    this.vertical = -1,
    this.scale = 1,
  });

  final List<StyledParagraph> paragraphs;
  final EdgeInsets padding;

  /// -1 at the top, 0 in the middle, 1 at the bottom.
  final double vertical;

  /// PowerPoint makes text smaller to fit its box.
  final double scale;
}

Future<List<Slide>> readPptx(String path) =>
    Isolate.run(() async => _PptxReader(await OfficePackage.open(path)).read());

class _PptxReader {
  _PptxReader(this._package);

  final OfficePackage _package;

  List<Slide> read() {
    final main = _package.related('', 'officeDocument');
    final root = main == null ? null : _package.xml(main)?.rootElement;
    if (main == null || root == null) {
      throw const DamagedOfficeFileException('There are no slides');
    }
    final size = root.child('sldSz');
    final slideSize = Size(
      _points(size?.number('cx') ?? 12192000),
      _points(size?.number('cy') ?? 6858000),
    );
    final parts = _package.relations(main);
    return [
      for (final id
          in root.child('sldIdLst')?.childElements ?? const <XmlElement>[])
        if (parts[id.getAttribute('r:id')] case final part?)
          _SlideReader(_package, part).read(slideSize),
    ];
  }
}

double _points(int emu) => emu / 12700;

/// How a level of a list looks, collected from the master to the paragraph.
class _LevelLook {
  const _LevelLook({
    this.run = const RunLook(),
    this.align,
    this.left,
    this.bullet,
  });

  final RunLook run;
  final String? align;
  final double? left;
  final String? bullet;

  _LevelLook colored(Color? color) => _LevelLook(
    run: run.under(RunLook(color: color)),
    align: align,
    left: left,
    bullet: bullet,
  );
}

class _SlideReader {
  _SlideReader(this._package, this._part) {
    _layoutPart = _package.related(_part, 'slideLayout');
    final layout = _layoutPart;
    _masterPart = layout == null
        ? null
        : _package.related(layout, 'slideMaster');
    final master = _masterPart;
    final theme = master == null ? null : _package.related(master, 'theme');
    _master = master == null ? null : _package.xml(master)?.rootElement;
    _layout = layout == null ? null : _package.xml(layout)?.rootElement;
    _slide = _package.xml(_part)!.rootElement;
    _colors = ThemeColors(
      theme == null ? null : _package.xml(theme)?.rootElement,
      _master?.child('clrMap'),
    );
  }

  final OfficePackage _package;
  final String _part;
  String? _layoutPart;
  String? _masterPart;
  XmlElement? _master;
  XmlElement? _layout;
  late final XmlElement _slide;
  late final ThemeColors _colors;
  late final _numberOf = {
    for (final (index, paragraph) in paragraphsOf(_package.xml(_part)!).indexed)
      paragraph: index,
  };

  /// The part whose shapes are being read, with the parts it refers to.
  late String _current;
  late Map<String, String> _relations;

  Slide read(Size size) {
    final shapes = <SlideShape>[];
    final showsMaster =
        _slide.attribute('showMasterSp') != '0' &&
        _layout?.attribute('showMasterSp') != '0';
    if (showsMaster) _readShapes(_masterPart, _master, shapes);
    if (_slide.attribute('showMasterSp') != '0') {
      _readShapes(_layoutPart, _layout, shapes);
    }
    _readShapes(_part, _slide, shapes);
    final (color, image) = _background();
    return Slide(size, color, image, shapes);
  }

  (Color, Uint8List?) _background() {
    for (final (part, root) in [
      (_part, _slide),
      (_layoutPart, _layout),
      (_masterPart, _master),
    ]) {
      final background = root?.path(['cSld', 'bg']);
      if (part == null || background == null) continue;
      final properties = background.child('bgPr');
      final id = properties?.path(['blipFill', 'blip'])?.attribute('embed');
      final image = _package.bytes(_package.relations(part)[id] ?? '');
      final color =
          _colors.fill(properties) ?? _colors.inside(background.child('bgRef'));
      return (color ?? const Color(0xFFFFFFFF), image);
    }
    return (const Color(0xFFFFFFFF), null);
  }

  void _readShapes(String? part, XmlElement? root, List<SlideShape> shapes) {
    final tree = root?.path(['cSld', 'spTree']);
    if (part == null || tree == null) return;
    _current = part;
    _relations = _package.relations(part);
    _readGroup(tree, (box) => box, shapes);
  }

  void _readGroup(
    XmlElement group,
    Rect Function(Rect) place,
    List<SlideShape> shapes,
  ) {
    for (final element in group.childElements) {
      switch (element.name.local) {
        case 'sp' || 'cxnSp':
          // The placeholders of layouts and masters only describe those of
          // the slide.
          if (_current != _part && _placeholder(element) != null) continue;
          final shape = _shape(element, place);
          if (shape != null) shapes.add(shape);
        case 'pic':
          final shape = _picture(element, place);
          if (shape != null) shapes.add(shape);
        case 'graphicFrame':
          final shape = _frame(element, place);
          if (shape != null) shapes.add(shape);
        case 'grpSp':
          _readGroup(element, _groupPlace(element, place), shapes);
      }
    }
  }

  // --- Places ---

  static Rect? _box(
    XmlElement? transform, [
    String at = 'off',
    String of = 'ext',
  ]) {
    final offset = transform?.child(at);
    final extent = transform?.child(of);
    if (offset == null || extent == null) return null;
    return Rect.fromLTWH(
      _points(offset.number('x') ?? 0),
      _points(offset.number('y') ?? 0),
      _points(extent.number('cx') ?? 0),
      _points(extent.number('cy') ?? 0),
    );
  }

  Rect Function(Rect) _groupPlace(XmlElement group, Rect Function(Rect) place) {
    final transform = group.path(['grpSpPr', 'xfrm']);
    final outer = _box(transform);
    final inner = _box(transform, 'chOff', 'chExt');
    if (outer == null || inner == null || inner.isEmpty) return place;
    final x = outer.width / inner.width;
    final y = outer.height / inner.height;
    return (box) => place(
      Rect.fromLTWH(
        outer.left + (box.left - inner.left) * x,
        outer.top + (box.top - inner.top) * y,
        box.width * x,
        box.height * y,
      ),
    );
  }

  // --- Placeholders ---

  static XmlElement? _placeholder(XmlElement shape) =>
      shape.childElements.firstOrNull?.path(['nvPr', 'ph']);

  static String _kind(XmlElement placeholder) =>
      switch (placeholder.attribute('type')) {
        'title' || 'ctrTitle' => 'title',
        'dt' => 'dt',
        'ftr' => 'ftr',
        'sldNum' => 'sldNum',
        _ => 'body',
      };

  /// The same placeholder on the layout and on the master, the nearest first.
  List<XmlElement> _parents(XmlElement shape) {
    final placeholder = _placeholder(shape);
    if (placeholder == null) return const [];
    final index = placeholder.attribute('idx');
    XmlElement? find(XmlElement? root, bool Function(XmlElement) test) {
      final tree = root?.path(['cSld', 'spTree']);
      for (final other in tree?.childrenNamed('sp') ?? const <XmlElement>[]) {
        final candidate = _placeholder(other);
        if (candidate != null && test(candidate)) return other;
      }
      return null;
    }

    bool sameKind(XmlElement other) => _kind(other) == _kind(placeholder);
    return [
      ?(index == null
              ? null
              : find(_layout, (other) => other.attribute('idx') == index)) ??
          find(_layout, sameKind),
      ?find(_master, sameKind),
    ];
  }

  // --- Shapes ---

  SlideShape? _shape(XmlElement element, Rect Function(Rect) place) {
    final parents = _parents(element);
    final all = [
      for (final shape in [element, ...parents]) ?shape.child('spPr'),
    ];
    XmlElement? transform;
    for (final properties in all) {
      transform ??= properties.child('xfrm');
    }
    final box = _box(transform);
    if (box == null) return null;
    final properties = element.child('spPr');
    final line = properties?.child('ln');
    final style = element.child('style');
    final hasFill = properties?.child('noFill') == null;
    final hasLine = line?.child('noFill') == null;
    return SlideShape(
      box: place(box),
      angle: (transform?.number('rot') ?? 0) / 60000 * pi / 180,
      fill: !hasFill
          ? null
          : _colors.fill(properties) ?? _colors.inside(style?.child('fillRef')),
      line: !hasLine
          ? null
          : _colors.fill(line) ?? _colors.inside(style?.child('lnRef')),
      lineWidth: _points(line?.number('w') ?? 9525),
      outline: element.name.local == 'cxnSp'
          ? 'line'
          : properties?.child('prstGeom')?.attribute('prst') ?? 'rect',
      image: _image(properties?.path(['blipFill', 'blip'])),
      text: _text(
        element.child('txBody'),
        parents: [for (final shape in parents) ?shape.child('txBody')],
        levels: _masterLevels(_placeholder(element)),
        color: _colors.inside(style?.child('fontRef')),
      ),
    );
  }

  Uint8List? _image(XmlElement? blip) =>
      _package.bytes(_relations[blip?.attribute('embed')] ?? '');

  SlideShape? _picture(XmlElement element, Rect Function(Rect) place) {
    final transform = element.path(['spPr', 'xfrm']);
    final box =
        _box(transform) ??
        _box(_parents(element).firstOrNull?.path(['spPr', 'xfrm']));
    if (box == null) return null;
    final image = _image(element.path(['blipFill', 'blip']));
    return SlideShape(
      box: place(box),
      angle: (transform?.number('rot') ?? 0) / 60000 * pi / 180,
      image: image,
      note: image == null ? ShapeNote.picture : null,
    );
  }

  SlideShape? _frame(XmlElement element, Rect Function(Rect) place) {
    final box = _box(element.child('xfrm'));
    if (box == null) return null;
    final table = element.path(['graphic', 'graphicData', 'tbl']);
    if (table == null) {
      return SlideShape(box: place(box), note: ShapeNote.chart);
    }
    return SlideShape(
      box: place(box),
      columnWidths: [
        for (final column
            in table.child('tblGrid')?.childElements ?? const <XmlElement>[])
          _points(column.number('w') ?? 914400),
      ],
      rows: [
        for (final row in table.childrenNamed('tr'))
          SlideRow(_points(row.number('h') ?? 0), [
            for (final cell in row.childrenNamed('tc'))
              if (cell.attribute('hMerge') != '1')
                SlideCell(
                  _text(
                    cell.child('txBody'),
                    levels: _masterLevels(null),
                    margins: cell.child('tcPr'),
                  ),
                  _colors.fill(cell.child('tcPr')),
                  cell.number('gridSpan') ?? 1,
                ),
          ]),
      ],
    );
  }

  // --- Text ---

  XmlElement? _masterLevels(XmlElement? placeholder) {
    final styles = _master?.child('txStyles');
    if (placeholder == null) return styles?.child('otherStyle');
    return switch (_kind(placeholder)) {
      'title' => styles?.child('titleStyle'),
      'body' => styles?.child('bodyStyle'),
      _ => styles?.child('otherStyle'),
    };
  }

  SlideText _text(
    XmlElement? body, {
    List<XmlElement> parents = const [],
    XmlElement? levels,
    Color? color,
    XmlElement? margins,
  }) {
    if (body == null) return const SlideText([]);
    final settings = [
      ?margins,
      for (final element in [body, ...parents]) ?element.child('bodyPr'),
    ];
    String? setting(String name) {
      for (final element in settings) {
        final value = element.attribute(name);
        if (value != null) return value;
      }
      return null;
    }

    double inset(String name, String cellName, int normal) => _points(
      int.tryParse(setting(name) ?? margins?.attribute(cellName) ?? '') ??
          normal,
    );
    final lists = [
      ?levels,
      for (final element in [...parents.reversed, body])
        ?element.child('lstStyle'),
    ];
    final fit = body.path(['bodyPr', 'normAutofit'])?.number('fontScale');
    return SlideText(
      [
        for (final paragraph in body.childrenNamed('p'))
          _paragraph(paragraph, lists, color),
      ],
      padding: EdgeInsets.fromLTRB(
        inset('lIns', 'marL', 91440),
        inset('tIns', 'marT', 45720),
        inset('rIns', 'marR', 91440),
        inset('bIns', 'marB', 45720),
      ),
      vertical: switch (setting('anchor')) {
        'ctr' => 0,
        'b' => 1,
        _ => -1,
      },
      scale: fit == null ? 1 : fit / 100000,
    );
  }

  StyledParagraph _paragraph(
    XmlElement paragraph,
    List<XmlElement> lists,
    Color? shapeColor,
  ) {
    final own = paragraph.child('pPr');
    final name = 'lvl${(own?.number('lvl') ?? 0) + 1}pPr';
    var look = const _LevelLook(run: RunLook(size: 18));
    for (final (index, list) in lists.indexed) {
      look = _over(look, list.child(name));
      // The style of the shape goes over the master, the rest over both.
      if (index == 0) look = look.colored(shapeColor);
    }
    look = _over(look, own);
    final nodes = textNodes(paragraph);
    final number = _numberOf[paragraph];
    return StyledParagraph(
      id: _current == _part && number != null
          ? paragraphId(_part, number)
          : null,
      pieces: [for (final node in nodes) nodeText(node)],
      looks: [
        for (final node in nodes)
          look.run.under(
            _runLook(
              (node.name.local == 'br' ? node : node.parentElement)?.child(
                'rPr',
              ),
            ),
          ),
      ],
      emptyLook: look.run.under(_runLook(paragraph.child('endParaRPr'))),
      align: switch (look.align) {
        'ctr' => TextAlign.center,
        'r' => TextAlign.right,
        'just' => TextAlign.justify,
        _ => TextAlign.start,
      },
      indent: look.left ?? 0,
      marker: nodes.isEmpty ? '' : look.bullet ?? '',
    );
  }

  _LevelLook _over(_LevelLook look, XmlElement? properties) {
    if (properties == null) return look;
    final left = properties.number('marL');
    return _LevelLook(
      run: look.run.under(_runLook(properties.child('defRPr'))),
      align: properties.attribute('algn') ?? look.align,
      left: left == null ? look.left : _points(left),
      bullet: properties.child('buNone') != null
          ? ''
          : properties.child('buChar') != null ||
                properties.child('buAutoNum') != null
          ? '•'
          : look.bullet,
    );
  }

  RunLook _runLook(XmlElement? properties) {
    if (properties == null) return const RunLook();
    bool? flag(String name) => switch (properties.attribute(name)) {
      null => null,
      '1' || 'true' => true,
      _ => false,
    };
    final size = properties.number('sz');
    final underline = properties.attribute('u');
    final strike = properties.attribute('strike');
    return RunLook(
      bold: flag('b'),
      italic: flag('i'),
      underline: underline == null ? null : underline != 'none',
      strike: strike == null ? null : strike != 'noStrike',
      size: size == null ? null : size / 100,
      color: _colors.fill(properties),
    );
  }
}
