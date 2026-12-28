import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/painting.dart';

import '../office_package.dart';
import '../pptx_reader.dart';
import '../shape_outline.dart';
import '../styled_text.dart';
import 'compound_file.dart';
import 'doc_drawings.dart';
import 'ppt_records.dart';

/// Reads slides of PowerPoint 97 to 2003 into what the viewer of PPTX shows.
Future<List<Slide>> readPpt(String path) async {
  final slides = await Isolate.run(() async {
    final bytes = await File(path).readAsBytes();
    return CompoundFile.isCompoundFile(bytes)
        ? PptReader(CompoundFile(bytes)).read()
        : null;
  });
  // Many programs give the old name to a new file.
  return slides ?? await readPptx(path);
}

abstract final class _Type {
  static const document = 1000;
  static const documentSettings = 1001;
  static const slideSettings = 1007;
  static const slidePlace = 1011;
  static const drawings = 1035;
  static const drawing = 1036;
  static const colors = 2032;
  static const textNumber = 3998;
  static const textKind = 3999;
  static const wideText = 4000;
  static const textStyles = 4001;
  static const masterStyles = 4003;
  static const narrowText = 4008;
  static const slideList = 4080;
  static const edit = 4085;
  static const places = 6002;
}

/// A text of a slide before it has its looks.
typedef _Text = ({int kind, String text, Uint8List? styles});

/// The colors and text styles that slides take from their master.
class _Master {
  const _Master(this.record, this.colors, this.styles);

  final PptRecord record;
  final List<Color> colors;
  final Map<int, List<PptLevel>> styles;
}

class PptReader {
  PptReader(CompoundFile file)
    : _bytes = file.stream('PowerPoint Document') ?? Uint8List(0),
      _pictures = file.stream('Pictures') ?? Uint8List(0) {
    final user = file.stream('Current User');
    if (user == null || user.length < 20 || _bytes.isEmpty) {
      throw const DamagedOfficeFileException('There are no slides');
    }
    if (user.u32(12) == 0xF3D1C4DF) {
      throw const DamagedOfficeFileException('Protected with a password');
    }
    _readPlaces(user.u32(16));
  }

  static const _white = Color(0xFFFFFFFF);
  static const _black = Color(0xFF000000);

  final Uint8List _bytes;
  final Uint8List _pictures;

  /// Where each part of the file is, by its number.
  final _places = <int, int>{};
  late final PptRecord _document;
  late final _images = _storedImages();
  final _masters = <int, _Master>{};
  int _count = 0;

  /// PowerPoint adds changes to the end; the newest places count.
  void _readPlaces(int lastEdit) {
    var next = lastEdit;
    int? documentNumber;
    final seen = <int>{};
    while (next != 0 && seen.add(next)) {
      final edit = PptRecord.at(_bytes, next);
      if (edit == null || edit.type != _Type.edit) break;
      documentNumber ??= edit.data.u32(16);
      final list = PptRecord.at(_bytes, edit.data.u32(12));
      if (list == null || list.type != _Type.places) break;
      var at = 0;
      while (at + 4 <= list.data.length) {
        final head = list.data.u32(at);
        at += 4;
        for (var i = 0; i < head >> 20; i++, at += 4) {
          _places.putIfAbsent((head & 0xFFFFF) + i, () => list.data.u32(at));
        }
      }
      next = edit.data.u32(8);
    }
    final document = _part(documentNumber);
    if (document == null || document.type != _Type.document) {
      throw const DamagedOfficeFileException('There is no document');
    }
    _document = document;
  }

  PptRecord? _part(int? number) {
    final place = _places[number];
    return place == null ? null : PptRecord.at(_bytes, place);
  }

  List<Slide> read() {
    final settings = _document.child(_Type.documentSettings)!.data;
    final size = Size(settings.i32(0) / 8, settings.i32(4) / 8);
    final masters = _document.child(_Type.slideList, instance: 1);
    for (final place in masters?.children ?? const <PptRecord>[]) {
      if (place.type != _Type.slidePlace) continue;
      final record = _part(place.data.u32(0));
      if (record != null) _masters[place.data.u32(12)] = _master(record);
    }
    final list = _document.child(_Type.slideList, instance: 0);
    final slides = <Slide>[];
    PptRecord? slide;
    var texts = <_Text>[];
    void add() {
      if (slide case final record?) slides.add(_slide(record, texts, size));
    }

    // The texts of a slide follow its place.
    final group = <PptRecord>[];
    for (final record in list?.children ?? const <PptRecord>[]) {
      if (record.type != _Type.slidePlace) {
        group.add(record);
        continue;
      }
      texts = _texts(group);
      add();
      group.clear();
      slide = _part(record.data.u32(0));
    }
    texts = _texts(group);
    add();
    if (slides.isEmpty) {
      throw const DamagedOfficeFileException('There are no slides');
    }
    return slides;
  }

  static List<Color> _colorsOf(PptRecord? record) {
    final data = record?.child(_Type.colors, instance: 1)?.data;
    return [
      if (data != null && data.length >= 32)
        for (var i = 0; i < 8; i++)
          Color.fromARGB(255, data[4 * i], data[4 * i + 1], data[4 * i + 2]),
    ];
  }

  _Master _master(PptRecord record) {
    final colors = _colorsOf(record);
    return _Master(record, colors, {
      for (final style in record.children)
        if (style.type == _Type.masterStyles)
          style.instance: PptStyleReader(
            style.data,
            colors,
          ).levels(style.instance),
    });
  }

  static List<_Text> _texts(Iterable<PptRecord> records) {
    final result = <_Text>[];
    for (final record in records) {
      final last = result.lastOrNull;
      switch (record.type) {
        case _Type.textKind:
          result.add((kind: record.data.u32(0), text: '', styles: null));
        case _Type.wideText when last != null:
          final text = record.data.utf16(0, record.data.length ~/ 2);
          result.last = (kind: last.kind, text: text, styles: null);
        case _Type.narrowText when last != null:
          final text = String.fromCharCodes(record.data);
          result.last = (kind: last.kind, text: text, styles: null);
        case _Type.textStyles when last != null:
          result.last = (kind: last.kind, text: last.text, styles: record.data);
      }
    }
    return result;
  }

  // --- Slides ---

  Slide _slide(PptRecord record, List<_Text> texts, Size size) {
    final settings = record.child(_Type.slideSettings)?.data;
    final hasSettings = settings != null && settings.length >= 22;
    final flags = hasSettings ? settings.u16(20) : 7;
    final master =
        _masters[hasSettings ? settings.u32(12) : 0] ??
        _masters.values.firstOrNull;
    final own = _colorsOf(record);
    final colors = flags & 2 != 0 || own.isEmpty ? master?.colors ?? own : own;
    final painter = _Painter(this, colors, master?.styles ?? const {});
    final (fill, image) =
        painter.background(flags & 4 != 0 ? master?.record : record) ??
        (colors.firstOrNull ?? _white, null);
    return Slide(size, fill, image, [
      if (flags & 1 != 0 && master != null)
        ...painter.shapes(master.record, const [], isMaster: true),
      ...painter.shapes(record, texts),
    ]);
  }

  List<Uint8List?> _storedImages() {
    final group = _document.child(_Type.drawings)?.child(0xF000)?.child(0xF001);
    return [
      for (final entry in group?.children ?? const <PptRecord>[])
        if (entry.type == storedPicture) _imageOf(entry.data),
    ];
  }

  Uint8List? _imageOf(Uint8List entry) {
    final place = entry.length < 32 ? -1 : entry.i32(28);
    if (place < 0 || place >= _pictures.length) return null;
    return officeRecords(_pictures.part(place, _pictures.length - place))
        .take(1)
        .map(officePicture)
        .firstOrNull;
  }
}

/// Where the shapes of a group are on the slide.
typedef _Place = ({double x, double y, double scaleX, double scaleY});

class _Painter {
  const _Painter(this._file, this._colors, this._styles);

  static const _wholeSlide = (x: 0.0, y: 0.0, scaleX: 1 / 8, scaleY: 1 / 8);

  final PptReader _file;
  final List<Color> _colors;
  final Map<int, List<PptLevel>> _styles;

  static PptRecord? _drawing(PptRecord? slide) =>
      slide?.child(_Type.drawing)?.child(0xF002);

  /// Null when it is that of the master or cannot be shown.
  (Color, Uint8List?)? background(PptRecord? slide) {
    final shape = _drawing(slide)?.child(0xF004);
    if (shape == null) return null;
    final settings = _settings(shape);
    final image = _image(settings[0x186]);
    final color = settings[0x181];
    if (image != null) return (PptReader._white, image);
    final fill = color == null ? null : drawingColor(color, _colors);
    return fill == null ? null : (fill, null);
  }

  Iterable<SlideShape> shapes(
    PptRecord slide,
    List<_Text> texts, {
    bool isMaster = false,
  }) sync* {
    final group = _drawing(slide)?.child(0xF003);
    if (group != null) yield* _group(group, _wholeSlide, texts, isMaster);
  }

  Iterable<SlideShape> _group(
    PptRecord group,
    _Place place,
    List<_Text> texts,
    bool isMaster,
  ) sync* {
    // The first shape is the group itself.
    var inside = place;
    for (final (index, record) in group.children.indexed) {
      if (record.type == 0xF003) {
        yield* _group(record, inside, texts, isMaster);
      } else if (record.type == 0xF004 && index == 0) {
        inside = _inside(record, place);
      } else if (record.type == 0xF004) {
        final shape = _shape(record, inside, texts, isMaster);
        if (shape != null) yield shape;
      }
    }
  }

  static Rect? _box(PptRecord shape, _Place place) {
    final onSlide = shape.child(0xF010)?.data;
    double left, top, right, bottom;
    if (onSlide != null && onSlide.length >= 8) {
      final isLong = onSlide.length >= 16;
      double at(int i) =>
          (isLong ? onSlide.i32(4 * i) : onSlide.i16(2 * i)).toDouble();
      (top, left, right, bottom) = (at(0), at(1), at(2), at(3));
    } else {
      final inGroup = shape.child(0xF00F)?.data;
      if (inGroup == null || inGroup.length < 16) return null;
      double at(int i) => inGroup.i32(4 * i).toDouble();
      (left, top, right, bottom) = (at(0), at(1), at(2), at(3));
    }
    return Rect.fromLTRB(
      place.x + left * place.scaleX,
      place.y + top * place.scaleY,
      place.x + right * place.scaleX,
      place.y + bottom * place.scaleY,
    );
  }

  static _Place _inside(PptRecord group, _Place place) {
    final own = group.child(0xF009)?.data;
    final box = _box(group, place);
    if (own == null || own.length < 16 || box == null) return place;
    final width = own.i32(8) - own.i32(0), height = own.i32(12) - own.i32(4);
    if (width == 0 || height == 0) return place;
    final scaleX = box.width / width, scaleY = box.height / height;
    return (
      x: box.left - own.i32(0) * scaleX,
      y: box.top - own.i32(4) * scaleY,
      scaleX: scaleX,
      scaleY: scaleY,
    );
  }

  static Map<int, int> _settings(PptRecord shape) => {
    for (final record in shape.children)
      if (record.type == 0xF00B)
        for (
          var i = 0;
          i < record.instance && 6 * i + 6 <= record.data.length;
          i++
        )
          record.data.u16(6 * i) & 0x3FFF: record.data.u32(6 * i + 2),
  };

  Uint8List? _image(int? number) => number == null || number == 0
      ? null
      : _file._images.elementAtOrNull(number - 1);

  SlideShape? _shape(
    PptRecord record,
    _Place place,
    List<_Text> texts,
    bool isMaster,
  ) {
    final head = record.child(0xF00A);
    final box = _box(record, place);
    if (head == null || box == null) return null;
    final settings = _settings(record);
    final data = record.child(0xF011);
    // In the master they only show where the texts of the slides go.
    final isPlaceholder = data?.child(3011) != null;
    if (isMaster && isPlaceholder) return null;

    bool isOn(int key, int bit, {required bool usually}) {
      final value = settings[key] ?? 0;
      return value >> (16 + bit) & 1 == 0 ? usually : value >> bit & 1 == 1;
    }

    final kind = head.instance;
    final isPicture = settings.containsKey(0x104);
    final isText = kind == 202 || isPlaceholder;
    final image = _image(settings[0x104]);
    final isFilled = isOn(0x1BF, 4, usually: !isText && !isPicture);
    final hasLine = isOn(0x1FF, 3, usually: !isText && !isPicture);
    final flips = head.data.u32(4);
    // A flat line of any direction is drawn turned.
    final isLine = kind == 20 || kind == 32;
    final way = Offset(box.width, box.height);
    final isRising = (flips & 0x40 != 0) != (flips & 0x80 != 0);
    return SlideShape(
      box: isLine
          ? Rect.fromCenter(center: box.center, width: way.distance, height: 0)
          : box,
      angle: isLine
          ? (isRising ? -way.direction : way.direction)
          : (settings[4] ?? 0).toSigned(32) / 65536 * pi / 180,
      fill: isFilled && !isLine
          ? drawingColor(settings[0x181] ?? 0x08000004, _colors)
          : null,
      line: hasLine
          ? drawingColor(settings[0x1C0] ?? 0x08000001, _colors)
          : null,
      lineWidth: (settings[0x1CB] ?? 9525) / 12700,
      outline: ShapeOutline(
        isLine
            ? 'line'
            : switch (kind) {
                2 => 'roundRect',
                3 => 'ellipse',
                _ => 'rect',
              },
      ),
      image: image,
      note: isPicture && image == null ? ShapeNote.picture : null,
      text: _text(record.child(0xF00D), settings, texts),
    );
  }

  // --- Texts ---

  SlideText _text(PptRecord? box, Map<int, int> settings, List<_Text> texts) {
    if (box == null) return const SlideText([]);
    final number = box.child(_Type.textNumber)?.data.u32(0);
    final text = number != null
        ? texts.elementAtOrNull(number)
        : PptReader._texts(box.children).firstOrNull;
    if (text == null || text.text.isEmpty) return const SlideText([]);
    double inset(int key, int usual) => (settings[key] ?? usual) / 12700;
    final isTitle = text.kind == 0 || text.kind == 6;
    return SlideText(
      _paragraphs(text),
      padding: EdgeInsets.fromLTRB(
        inset(0x81, 91440),
        inset(0x82, 45720),
        inset(0x83, 91440),
        inset(0x84, 45720),
      ),
      vertical: switch (settings[0x87] ?? (isTitle ? 1 : 0)) {
        1 || 4 => 0,
        2 || 5 || 7 || 9 => 1,
        _ => -1,
      },
    );
  }

  PptLevel _usual(int kind, int level) {
    final base = switch (kind) {
      6 => 0,
      5 || 7 || 8 => 1,
      _ => kind,
    };
    var result = (
      paragraph: const PptParagraph(),
      look: RunLook(
        size: base == 0
            ? 44
            : base == 1
            ? 28
            : 18,
        color: _colors.elementAtOrNull(base == 0 ? 3 : 1) ?? PptReader._black,
      ),
    );
    for (final type in {base, kind}) {
      for (final above in (_styles[type] ?? const <PptLevel>[]).take(
        level + 1,
      )) {
        result = (
          paragraph: result.paragraph.under(above.paragraph),
          look: result.look.under(above.look),
        );
      }
    }
    return result;
  }

  List<StyledParagraph> _paragraphs(_Text text) {
    final letters = text.text;
    final layouts = <({int end, int level, PptParagraph paragraph})>[];
    final looks = <({int end, RunLook look})>[];
    final styles = text.styles;
    if (styles != null) {
      try {
        // The settings also cover the end sign of the text.
        final reader = PptStyleReader(styles, _colors);
        for (var end = 0; end <= letters.length && !reader.isAtEnd;) {
          end += reader.u32();
          final level = reader.u16();
          layouts.add((end: end, level: level, paragraph: reader.paragraph()));
        }
        for (var end = 0; end <= letters.length && !reader.isAtEnd;) {
          end += reader.u32();
          looks.add((end: end, look: reader.look()));
        }
      } on RangeError {
        // The text is there without its looks.
      }
    }
    final result = <StyledParagraph>[];
    var start = 0;
    for (final line in letters.split('\r')) {
      final layout = layouts.where((one) => start < one.end).firstOrNull;
      final level = layout?.level ?? 0;
      final usual = _usual(text.kind, level);
      final paragraph = usual.paragraph.under(
        layout?.paragraph ?? const PptParagraph(),
      );
      final pieces = <String>[], pieceLooks = <RunLook>[];
      final end = start + line.length;
      for (var at = start; at < end;) {
        final run = looks.where((one) => at < one.end).firstOrNull;
        final to = min(run?.end ?? end, end);
        pieces.add(
          line.substring(at - start, to - start).replaceAll('\v', '\n'),
        );
        pieceLooks.add(usual.look.under(run?.look ?? const RunLook()));
        at = to;
      }
      final hasBullet = (paragraph.hasBullet ?? false) && line.isNotEmpty;
      result.add(
        StyledParagraph(
          id: '${_file._count++}',
          pieces: pieces,
          looks: pieceLooks,
          align: switch (paragraph.align) {
            1 => TextAlign.center,
            2 => TextAlign.right,
            3 => TextAlign.justify,
            _ => TextAlign.start,
          },
          indent: level * 18,
          marker: hasBullet ? _bullet(paragraph.bullet) : '',
          emptyLook: usual.look,
        ),
      );
      start = end + 1;
    }
    return result;
  }

  /// Signs of the Wingdings font have no letter of their own.
  static String _bullet(int? sign) =>
      const {0x2013: '–', 0x2D: '-', 0xBB: '»'}[sign] ?? '•';
}
