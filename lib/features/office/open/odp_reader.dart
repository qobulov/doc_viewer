import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:xml/xml.dart';

import '../docx_reader.dart';
import '../office_package.dart';
import '../pptx_reader.dart';
import '../shape_outline.dart';
import '../styled_text.dart';
import 'odf_styles.dart';
import 'odt_reader.dart';

/// Reads slides of LibreOffice into what the viewer of PPTX shows.
Future<List<Slide>> readOdp(String path) => Isolate.run(() async {
  final package = await OfficePackage.open(path, proof: 'content.xml');
  return _OdpReader(package, OdfStyles(package)).read();
});

class _OdpReader {
  _OdpReader(this._package, this._styles) : _text = OdfText(_package, _styles);

  final OfficePackage _package;
  final OdfStyles _styles;
  final OdfText _text;
  late final _masters = {
    for (final master
        in _package
                .xml('styles.xml')
                ?.rootElement
                .child('master-styles')
                ?.childrenNamed('master-page') ??
            const <XmlElement>[])
      master.attribute('name'): master,
  };

  List<Slide> read() {
    final body = _package.xml('content.xml')!.rootElement.path(const [
      'body',
      'presentation',
    ]);
    final slides = [
      for (final page in body?.childrenNamed('page') ?? const <XmlElement>[])
        _slide(page),
    ];
    if (slides.isEmpty) {
      throw const DamagedOfficeFileException('There are no slides');
    }
    return slides;
  }

  Slide _slide(XmlElement page) {
    final master = _masters[page.attribute('master-page-name')];
    final (fill, image) =
        _background(page.attribute('style-name')) ??
        _background(master?.attribute('style-name')) ??
        (const Color(0xFFFFFFFF), null);
    return Slide(_size(master), fill, image, [
      if (master != null)
        for (final shape in master.childElements)
          // The empty boxes for the texts of the slides.
          if (shape.attribute('placeholder') != 'true' &&
              !const {
                'title', 'outline', 'subtitle', 'date-time', 'footer', //
                'page-number', 'notes',
              }.contains(shape.attribute('class')))
            ..._shapes(shape),
      for (final shape in page.childElements) ..._shapes(shape),
    ]);
  }

  Size _size(XmlElement? master) {
    final layout = _styles
        .named('page-layout', master?.attribute('page-layout-name'))
        ?.child('page-layout-properties');
    return Size(
      odfLength(layout?.attribute('page-width')) ?? 720,
      odfLength(layout?.attribute('page-height')) ?? 540,
    );
  }

  (Color, Uint8List?)? _background(String? style) {
    String? setting(String key) =>
        _styles.setting('drawing-page', style, 'drawing-page-properties', key);
    switch (setting('fill')) {
      case 'solid':
        final color = odfColor(setting('fill-color'));
        return color == null ? null : (color, null);
      case 'bitmap':
        final image = _styles.named('fill-image', setting('fill-image-name'));
        final bytes = _text.imageAt(image?.attribute('href') ?? '');
        return bytes == null ? null : (const Color(0xFFFFFFFF), bytes);
      case 'gradient':
        final color = _gradient(setting('fill-gradient-name'));
        return color == null ? null : (color, null);
    }
    return null;
  }

  /// One color stands for the whole gradient.
  Color? _gradient(String? name) =>
      odfColor(_styles.named('gradient', name)?.attribute('start-color'));

  Iterable<SlideShape> _shapes(XmlElement element) sync* {
    switch (element.name.local) {
      case 'g':
        for (final inner in element.childElements) {
          yield* _shapes(inner);
        }
      case 'line' || 'connector':
        yield _line(element);
      case 'frame' || 'custom-shape' || 'rect' || 'ellipse' || 'circle':
        if (_box(element) case final box?) yield _shape(element, box);
    }
  }

  static Rect? _box(XmlElement element) {
    double length(String name) => odfLength(element.attribute(name)) ?? 0;
    final width = length('width'), height = length('height');
    if (width <= 0 && height <= 0) return null;
    // A turned shape has its place in the transform.
    final move = RegExp(r'translate\s*\(([^ ,)]+)[ ,]+([^)]+)\)')
        .firstMatch(element.attribute('transform') ?? '');
    return Rect.fromLTWH(
      odfLength(move?[1]) ?? length('x'),
      odfLength(move?[2]?.trim()) ?? length('y'),
      width,
      height,
    );
  }

  String? _graphic(XmlElement element, String key) {
    final isPlaceholder = element.attributes.any(
      (attribute) =>
          attribute.name.prefix == 'presentation' &&
          attribute.name.local == 'style-name',
    );
    return _styles.setting(
      isPlaceholder ? 'presentation' : 'graphic',
      element.attribute('style-name'),
      'graphic-properties',
      key,
    );
  }

  SlideShape _line(XmlElement element) {
    double length(String name) => odfLength(element.attribute(name)) ?? 0;
    final start = Offset(length('x1'), length('y1'));
    final end = Offset(length('x2'), length('y2'));
    final way = end - start;
    final width = max(1.0, odfLength(_graphic(element, 'stroke-width')) ?? 1);
    return SlideShape(
      // Lies flat around its middle and is turned.
      box: Rect.fromCenter(
        center: (start + end) / 2,
        width: way.distance,
        height: 0,
      ),
      angle: way.direction,
      line:
          odfColor(_graphic(element, 'stroke-color')) ??
          const Color(0xFF000000),
      lineWidth: width,
      outline: const ShapeOutline('line'),
    );
  }

  SlideShape _shape(XmlElement element, Rect box) {
    final table = element.child('table');
    if (table != null) return _table(table, box);
    final image = element.child('image');
    final object = element.child('object');
    if (image != null || object != null) {
      final bytes = _text.imageAt(image?.attribute('href') ?? '');
      return SlideShape(
        box: box,
        image: bytes,
        note: bytes == null ? ShapeNote.picture : null,
      );
    }
    final hasLine = !const {null, 'none'}.contains(_graphic(element, 'stroke'));
    final kind = element.child('enhanced-geometry')?.attribute('type') ?? '';
    return SlideShape(
      box: box,
      fill: switch (_graphic(element, 'fill')) {
        'solid' => odfColor(_graphic(element, 'fill-color')),
        'gradient' => _gradient(_graphic(element, 'fill-gradient-name')),
        _ => null,
      },
      line: hasLine ? odfColor(_graphic(element, 'stroke-color')) : null,
      lineWidth: max(0.75, odfLength(_graphic(element, 'stroke-width')) ?? 0),
      outline: ShapeOutline(switch (element.name.local) {
        'ellipse' || 'circle' => 'ellipse',
        _ when kind.endsWith('ellipse') => 'ellipse',
        _ when kind == 'round-rectangle' || kind.endsWith('roundRect') =>
          'roundRect',
        _ => 'rect',
      }),
      text: _textOf(element),
    );
  }

  SlideText _textOf(XmlElement element) {
    final style = element.attribute('style-name');
    final family = _styles.named('presentation', style) != null
        ? 'presentation'
        : 'graphic';
    final box = element.child('text-box') ?? element;
    final paragraphs = [
      for (final block in _text.blocks(box, base: _styles.look(family, style)))
        if (block is DocParagraph) _aligned(block.text, family, style),
    ];
    double padding(String side) =>
        odfLength(_graphic(element, 'padding-$side')) ?? 5;
    return SlideText(
      paragraphs,
      padding: EdgeInsets.fromLTRB(
        padding('left'),
        padding('top'),
        padding('right'),
        padding('bottom'),
      ),
      vertical: switch (_graphic(element, 'textarea-vertical-align')) {
        'middle' => 0,
        'bottom' => 1,
        _ => -1,
      },
    );
  }

  /// The box gives the side when the paragraph itself does not.
  StyledParagraph _aligned(
    StyledParagraph text,
    String family,
    String? style,
  ) => text.align != TextAlign.start
      ? text
      : StyledParagraph(
          id: text.id,
          pieces: text.pieces,
          looks: text.looks,
          align: _styles.align(family, style),
          indent: text.indent,
          marker: text.marker,
          emptyLook: text.emptyLook,
        );

  SlideShape _table(XmlElement table, Rect box) {
    final rows = table.descendantsNamed('table-row').toList();
    return SlideShape(
      box: box,
      columnWidths: _text.columnWidths(table),
      rows: [
        for (final row in rows)
          SlideRow(box.height / rows.length, [
            for (final cell in row.childrenNamed('table-cell'))
              SlideCell(
                SlideText([
                  for (final block in _text.blocks(cell))
                    if (block is DocParagraph) block.text,
                ], padding: const EdgeInsets.all(4)),
                _text.cellFill(cell) ??
                    odfColor(
                      _styles.setting(
                        'table-cell',
                        cell.attribute('style-name'),
                        'graphic-properties',
                        'fill-color',
                      ),
                    ),
                cell.number('number-columns-spanned') ?? 1,
              ),
          ]),
      ],
    );
  }
}
