import 'dart:math';

import 'package:flutter/material.dart';

import '../../shared/app_icons.dart';
import '../../shared/device_picture.dart';
import '../../shared/platform.dart';
import 'folder_entry.dart';
import 'local_file.dart';

/// What the sheet of a file type shows: a picture or up to four letters.
typedef _Look = ({Color color, IconData? glyph, String letters});

_Look _glyph(int color, IconData glyph) =>
    (color: Color(0xFF000000 | color), glyph: glyph, letters: '');

_Look _letters(int color, String letters) =>
    (color: Color(0xFF000000 | color), glyph: null, letters: letters);

final _word = _letters(0x2F66B5, 'W');
final _excel = _letters(0x2C7D4F, 'X');
final _slides = _letters(0xC8552F, 'P');
final _settings = _glyph(0x6B7280, Icons.tune_rounded);
final _shell = _glyph(0x3F4C57, Icons.terminal_rounded);
final _docker = _glyph(0x2A85C4, Icons.directions_boat_rounded);
final _git = _glyph(0xCF5236, Icons.account_tree_rounded);
final _database = _glyph(0x4F6D8F, Icons.storage_rounded);
final _styles = _letters(0x4A67B8, 'CSS');
final _markdown = _letters(0x4B5563, 'M↓');
final _python = _letters(0x3B729F, 'PY');
final _javascript = _letters(0xB98E10, 'JS');
final _typescript = _letters(0x3472B8, 'TS');
final _react = _letters(0x2B8CA3, '<>');
final _cpp = _letters(0x3D6A9E, 'C++');
final _package = _glyph(0x4C9A5B, Icons.android_rounded);

/// Types with a look of their own; the others have the look of their category.
final _looks = <String, _Look>{
  'pdf': _letters(0xC93F3F, 'PDF'),
  for (final type in const ['doc', 'docx', 'docm', 'dotx', 'odt', 'rtf'])
    type: _word,
  for (final type in const ['xls', 'xlsx', 'xlsm', 'xltx', 'ods', 'csv'])
    type: _excel,
  for (final type in const ['ppt', 'pptx', 'pptm', 'ppsx', 'pps', 'odp'])
    type: _slides,
  'md': _markdown,
  'markdown': _markdown,
  'log': _glyph(0x7A6A55, Icons.receipt_long_rounded),
  'json': _letters(0x9A7B1F, '{ }'),
  'jsonl': _letters(0x9A7B1F, '{ }'),
  'json5': _letters(0x9A7B1F, '{ }'),
  'xml': _letters(0xB0682B, '</>'),
  'html': _letters(0xD0592C, '</>'),
  'htm': _letters(0xD0592C, '</>'),
  'svg': _glyph(0xC77F1C, Icons.polyline_rounded),
  for (final type in const ['css', 'scss', 'sass', 'less']) type: _styles,
  for (final type in const ['yaml', 'yml', 'toml', 'ini', 'conf', 'cfg'])
    type: _settings,
  'env': _glyph(0x8A7A2E, Icons.key_rounded),
  for (final type in const ['sh', 'bash', 'zsh', 'fish', 'bat', 'cmd', 'ps1'])
    type: _shell,
  'dockerfile': _docker,
  'containerfile': _docker,
  'dockerignore': _docker,
  'gitignore': _git,
  'gitattributes': _git,
  'diff': _git,
  'patch': _git,
  'go': _letters(0x178CA8, 'GO'),
  'mod': _letters(0x178CA8, 'GO'),
  'sum': _letters(0x178CA8, 'GO'),
  'py': _python,
  'ipynb': _python,
  'js': _javascript,
  'mjs': _javascript,
  'cjs': _javascript,
  'ts': _typescript,
  'jsx': _react,
  'tsx': _react,
  'vue': _letters(0x3A9A6E, 'V'),
  'java': _letters(0xB5542E, 'JV'),
  'kt': _letters(0x7E5BC2, 'KT'),
  'kts': _letters(0x7E5BC2, 'KT'),
  'gradle': _letters(0x2F6B6B, 'GR'),
  'dart': _letters(0x1D7FA8, 'DT'),
  'swift': _letters(0xD9603A, 'SW'),
  'rs': _letters(0x9C5A3C, 'RS'),
  'rb': _letters(0xB23A3A, 'RB'),
  'php': _letters(0x666FA8, 'PHP'),
  'c': _letters(0x3D6A9E, 'C'),
  'h': _letters(0x3D6A9E, 'H'),
  'cpp': _cpp,
  'cc': _cpp,
  'hpp': _cpp,
  'cs': _letters(0x5F8A3A, 'C#'),
  'sql': _database,
  'prisma': _database,
  'proto': _letters(0x4C7A5D, 'PB'),
  'apk': _package,
  'apks': _package,
  'xapk': _package,
  'aab': _package,
  'db': _database,
  'sqlite': _database,
  'sqlite3': _database,
  'exe': _glyph(0x4C6A92, Icons.window_rounded),
  'msi': _glyph(0x4C6A92, Icons.window_rounded),
  'iso': _glyph(0x6D6D7A, Icons.album_rounded),
  'psd': _letters(0x2C6FA6, 'PS'),
  'gif': _letters(0x8E55B8, 'GIF'),
};

_Look _lookOf(String name) {
  final lower = name.toLowerCase();
  if (lower.contains('dockerfile') || lower.startsWith('docker-compose')) {
    return _docker;
  }
  if (lower.startsWith('.env')) return _looks['env']!;
  final category = FileCategory.of(name);
  return _looks[extensionOf(lower)] ??
      _looks[lower.replaceFirst('.', '')] ??
      (color: category.color, glyph: category.icon, letters: '');
}

/// A small sheet of paper in the color of the file type. A picture shows
/// itself when its [path] is known.
class FileIcon extends StatelessWidget {
  const FileIcon({super.key, required this.name, this.path, this.size = 44});

  FileIcon.entry(FolderEntry entry, {super.key, this.size = 44})
    : name = entry.name,
      path = entry.uri.startsWith('file:') && entry.size < _maxPictureBytes
          ? Uri.parse(entry.uri).toFilePath()
          : null;

  static const _maxPictureBytes = 40 * 1024 * 1024;

  final String name;
  final String? path;
  final double size;

  @override
  Widget build(BuildContext context) {
    final path = this.path;
    final sheet = _Sheet(name: name, size: size);
    if (path == null ||
        path.isEmpty ||
        !previewedImages.contains(extensionOf(name))) {
      return ExcludeSemantics(child: sheet);
    }
    final pixels = (size * MediaQuery.devicePixelRatioOf(context)).round();
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(size * 0.2),
          child: Image(
            image: ResizeImage(
              DevicePicture(path),
              width: pixels,
              height: pixels,
              policy: ResizeImagePolicy.fit,
            ),
            fit: BoxFit.cover,
            frameBuilder: (_, image, frame, _) => frame == null ? sheet : image,
            errorBuilder: (_, _, _) => sheet,
          ),
        ),
      ),
    );
  }
}

class _Sheet extends StatelessWidget {
  const _Sheet({required this.name, required this.size});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final look = _lookOf(name);
    final extension = extensionOf(name).toUpperCase();
    // "PDF" under "PDF" says nothing new.
    final label = look.letters == extension || extension.length > 5
        ? ''
        : extension;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _SheetPainter(look.color),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            size * 0.16,
            size * 0.2,
            size * 0.16,
            size * 0.07,
          ),
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: look.glyph != null
                      ? Icon(look.glyph, size: size * 0.42, color: Colors.white)
                      : _text(look.letters, size * 0.36),
                ),
              ),
              if (label.isNotEmpty) _text(label, size * 0.19),
            ],
          ),
        ),
      ),
    );
  }

  static Widget _text(String text, double size) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(
      text,
      textScaler: TextScaler.noScaling,
      style: TextStyle(
        color: Colors.white,
        fontSize: size,
        height: 1.1,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

class _SheetPainter extends CustomPainter {
  const _SheetPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    final sheet = Rect.fromLTRB(side * 0.11, side * 0.02, side * 0.89, side);
    final corner = side * 0.24, round = Radius.circular(side * 0.11);
    final shape = Path()
      ..moveTo(sheet.left + round.x, sheet.top)
      ..lineTo(sheet.right - corner, sheet.top)
      ..lineTo(sheet.right, sheet.top + corner)
      ..lineTo(sheet.right, sheet.bottom - round.x)
      ..arcToPoint(Offset(sheet.right - round.x, sheet.bottom), radius: round)
      ..lineTo(sheet.left + round.x, sheet.bottom)
      ..arcToPoint(Offset(sheet.left, sheet.bottom - round.x), radius: round)
      ..lineTo(sheet.left, sheet.top + round.x)
      ..arcToPoint(Offset(sheet.left + round.x, sheet.top), radius: round)
      ..close();
    canvas.drawPath(
      shape,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(color, Colors.white, 0.12)!,
            Color.lerp(color, Colors.black, 0.08)!,
          ],
        ).createShader(sheet),
    );
    final fold = Path()
      ..moveTo(sheet.right - corner, sheet.top)
      ..lineTo(sheet.right - corner, sheet.top + corner - round.x / 2)
      ..arcToPoint(
        Offset(sheet.right - corner + round.x / 2, sheet.top + corner),
        radius: Radius.circular(min(round.x / 2, corner)),
        clockwise: false,
      )
      ..lineTo(sheet.right, sheet.top + corner)
      ..close();
    canvas.drawPath(fold, Paint()..color = const Color(0x66FFFFFF));
  }

  @override
  bool shouldRepaint(_SheetPainter old) => old.color != color;
}

class FolderIcon extends StatelessWidget {
  const FolderIcon({super.key, this.glyph, this.size = 44});

  /// A folder when it is null.
  final IconData? glyph;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: Icon(
      glyph ?? AppIcons.folder,
      // The glyphs of Apple fill their square.
      size: isIos ? size * 0.8 : size,
      color: Theme.of(context).brightness == Brightness.light
          ? const Color(0xFFD9A441)
          : const Color(0xFFC9994A),
    ),
  );
}
