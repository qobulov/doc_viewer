import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import '../office/office_package.dart' show OfficeXml;
import '../viewer/text_lines.dart' show decodeText;

class DamagedBookException implements Exception {}

/// The whole book in memory; a chapter is an HTML page with its pictures.
class Book {
  const Book(this.title, this.chapters);

  final String title;
  final List<Chapter> chapters;

  /// The chapter a link leads to; -1 when it leads out of the book.
  int indexOf(String path) =>
      chapters.indexWhere((chapter) => chapter.path == path);
}

class Chapter {
  const Chapter({required this.path, required this.title, required this.html});

  final String path;

  /// Empty when the book has no name for it.
  final String title;
  final String html;
}

Future<Book> readBook(String path) => Isolate.run(() async {
  final bytes = await File(path).readAsBytes();
  // Books in FB2 are also passed on inside of a ZIP file.
  if (bytes.length > 4 && bytes[0] == 0x50 && bytes[1] == 0x4B) {
    final archive = ZipDecoder().decodeBytes(bytes);
    final inner = archive.files
        .where((file) => file.name.toLowerCase().endsWith('.fb2'))
        .firstOrNull;
    return inner == null
        ? _EpubReader(archive).read()
        : _Fb2Reader(inner.readBytes()!).read();
  }
  return _Fb2Reader(bytes).read();
});

/// The picture on the cover; null when the book does not name one.
Future<Uint8List?> readCover(String path) => Isolate.run(() async {
  final bytes = await File(path).readAsBytes();
  if (bytes.length < 4 || bytes[0] != 0x50 || bytes[1] != 0x4B) {
    return _Fb2Reader(bytes).cover();
  }
  return _EpubReader(ZipDecoder().decodeBytes(bytes)).cover();
});

String _dataLink(Uint8List bytes, String type) =>
    'data:$type;base64,${base64.encode(bytes)}';

class _EpubReader {
  _EpubReader(this._archive);

  static const _imageTypes = {
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'gif': 'image/gif',
    'svg': 'image/svg+xml',
    'webp': 'image/webp',
  };

  final Archive _archive;

  XmlElement? _xml(String path) {
    final bytes = _archive.find(path)?.readBytes();
    if (bytes == null) return null;
    try {
      return XmlDocument.parse(decodeText(bytes)).rootElement;
    } on XmlException {
      return null;
    }
  }

  static String _resolve(String from, String link) =>
      Uri.decodeComponent(Uri.parse(from).resolve(link).path);

  String? get _mainPath =>
      _xml('META-INF/container.xml')
          ?.descendantsNamed('rootfile')
          .firstOrNull
          ?.attribute('full-path');

  Uint8List? cover() {
    final main = _mainPath;
    final root = main == null ? null : _xml(main);
    if (root == null) return null;
    final id = root
        .descendantsNamed('meta')
        .where((meta) => meta.attribute('name') == 'cover')
        .firstOrNull
        ?.attribute('content');
    final link = root
        .descendantsNamed('item')
        .where(
          (item) =>
              (item.attribute('properties') ?? '').contains('cover-image') ||
              (id != null && item.attribute('id') == id),
        )
        .firstOrNull
        ?.attribute('href');
    return link == null
        ? null
        : _archive.find(_resolve(main!, link))?.readBytes();
  }

  Book read() {
    final main = _mainPath;
    final root = main == null ? null : _xml(main);
    if (root == null) throw DamagedBookException();
    final items = {
      for (final item in root.descendantsNamed('item'))
        item.attribute('id'): item,
    };
    String? pathOf(XmlElement? item) => switch (item?.attribute('href')) {
      final link? => _resolve(main!, link),
      null => null,
    };
    final titles = _titles([
      for (final item in items.values)
        if ((item.attribute('properties') ?? '').split(' ').contains('nav') ||
            item.attribute('media-type') == 'application/x-dtbncx+xml')
          ?pathOf(item),
    ]);
    final chapters = [
      for (final place in root.descendantsNamed('itemref'))
        if (pathOf(items[place.attribute('idref')]) case final path?)
          if (_archive.find(path)?.readBytes() case final bytes?)
            Chapter(
              path: path,
              title: titles[path] ?? '',
              html: _withParts(path, decodeText(bytes)),
            ),
    ];
    if (chapters.isEmpty) throw DamagedBookException();
    final title = root.descendantsNamed('title').firstOrNull?.innerText.trim();
    return Book(title ?? '', chapters);
  }

  /// The names of the chapters from the table of contents, new or old kind.
  Map<String, String> _titles(List<String> contents) {
    final result = <String, String>{};
    for (final path in contents) {
      final root = _xml(path);
      if (root == null) continue;
      for (final link in root.descendantsNamed('a')) {
        final target = link.attribute('href');
        if (target == null) continue;
        result.putIfAbsent(
          _resolve(path, target),
          () => _clean(link.innerText),
        );
      }
      for (final point in root.descendantsNamed('navPoint')) {
        final target = point.child('content')?.attribute('src');
        if (target == null) continue;
        result.putIfAbsent(
          _resolve(path, target),
          () => _clean(point.child('navLabel')?.innerText ?? ''),
        );
      }
    }
    return result;
  }

  static String _clean(String text) =>
      text.replaceAll(RegExp(r'\s+'), ' ').trim();

  /// The page cannot load files, so pictures and styles are put into it.
  String _withParts(String path, String html) {
    final withStyles = html.replaceAllMapped(
      RegExp(
        r'<link\b[^>]*?href\s*=\s*"([^"]+\.css)"[^>]*>',
        caseSensitive: false,
      ),
      (match) {
        final bytes = _archive.find(_resolve(path, match[1]!))?.readBytes();
        return bytes == null ? '' : '<style>${decodeText(bytes)}</style>';
      },
    );
    return withStyles.replaceAllMapped(
      RegExp(
        r'''(<(?:img|image)\b[^>]*?(?:src|href)\s*=\s*)["']([^"']+)["']''',
        caseSensitive: false,
      ),
      (match) {
        final type =
            _imageTypes[match[2]!.split('.').last.toLowerCase()] ?? 'image/png';
        final bytes = match[2]!.startsWith('data:')
            ? null
            : _archive.find(_resolve(path, match[2]!))?.readBytes();
        return bytes == null
            ? match[0]!
            : '${match[1]}"${_dataLink(bytes, type)}"';
      },
    );
  }
}

/// FB2: one XML file, common for books in Russian.
class _Fb2Reader {
  _Fb2Reader(Uint8List bytes) : _root = _parse(bytes);

  static XmlElement _parse(Uint8List bytes) {
    final root = XmlDocument.parse(decodeText(bytes)).rootElement;
    if (root.name.local != 'FictionBook') throw DamagedBookException();
    return root;
  }

  static const _tags = {
    'p': 'p', 'strong': 'b', 'emphasis': 'i', 'strikethrough': 's', //
    'sub': 'sub', 'sup': 'sup', 'code': 'code', 'table': 'table', 'tr': 'tr',
    'td': 'td', 'th': 'th', 'cite': 'blockquote', 'epigraph': 'blockquote',
    'poem': 'blockquote', 'stanza': 'p', 'v': 'div', 'subtitle': 'h3',
    'text-author': 'address', 'section': 'section',
  };

  final XmlElement _root;
  late final _pictures = {
    for (final picture in _root.childrenNamed('binary'))
      picture.attribute('id'): picture,
  };

  /// Notes are shown in a chapter of their own.
  final _chapterOfId = <String, String>{};

  Book read() {
    final info = _root.path(const ['description', 'title-info']);
    final sections = <(String, List<XmlElement>)>[];
    for (final body in _root.childrenNamed('body')) {
      var start = <XmlElement>[];
      for (final element in body.childElements) {
        if (element.name.local != 'section') {
          start.add(element);
          continue;
        }
        // The heading of the book stands with its first chapter.
        final title = _titleOf(element);
        sections.add((
          title.isEmpty && start.isNotEmpty ? _titleOf(body) : title,
          [...start, element],
        ));
        start = [];
      }
      if (start.isNotEmpty) sections.add((_titleOf(body), start));
    }
    if (sections.isEmpty) throw DamagedBookException();
    for (final (index, (_, elements)) in sections.indexed) {
      for (final element in elements) {
        for (final one in [element, ...element.descendantElements]) {
          final id = one.attribute('id');
          if (id != null) _chapterOfId.putIfAbsent(id, () => '$index');
        }
      }
    }
    final cover = info?.child('coverpage');
    return Book(info?.child('book-title')?.innerText.trim() ?? '', [
      for (final (index, (title, elements)) in sections.indexed)
        Chapter(
          path: '$index',
          title: title,
          html: [
            if (index == 0 && cover != null) _html(cover),
            ...elements.map(_html),
          ].join(),
        ),
    ]);
  }

  Uint8List? cover() {
    final link = _root
        .path(const ['description', 'title-info', 'coverpage', 'image'])
        ?.attribute('href');
    final picture = link == null || link.isEmpty
        ? null
        : _pictures[link.substring(1)];
    return picture == null
        ? null
        : base64.decode(picture.innerText.replaceAll(RegExp(r'\s'), ''));
  }

  static String _titleOf(XmlElement element) =>
      element
          .child('title')
          ?.childElements
          .map((line) => line.innerText.trim())
          .where((line) => line.isNotEmpty)
          .join('. ') ??
      '';

  String _html(XmlElement element) {
    final inside = StringBuffer();
    for (final node in element.children) {
      if (node is XmlElement) {
        inside.write(_html(node));
      } else if (node.value case final text?
          when node is XmlText || node is XmlCDATA) {
        inside.write(const HtmlEscape(HtmlEscapeMode.element).convert(text));
      }
    }
    final id = element.attribute('id');
    final mark = id == null ? '' : ' id="${_escape(id)}"';
    switch (element.name.local) {
      case 'title':
        return '<h2>$inside</h2>';
      case 'empty-line':
        return '<br>';
      case 'image':
        return _picture(element);
      case 'a':
        final link = element.attribute('href') ?? '';
        final target = link.startsWith('#') ? link.substring(1) : null;
        final chapter = _chapterOfId[target];
        return '<a href="${_escape(chapter == null ? link : '$chapter$link')}">'
            '$inside</a>';
    }
    final tag = _tags[element.name.local];
    return tag == null ? '$inside' : '<$tag$mark>$inside</$tag>';
  }

  static String _escape(String text) => const HtmlEscape().convert(text);

  String _picture(XmlElement element) {
    final link = element.attribute('href') ?? '';
    final picture = link.isEmpty ? null : _pictures[link.substring(1)];
    if (picture == null) return '';
    final data = picture.innerText.replaceAll(RegExp(r'\s'), '');
    final type = _escape(picture.attribute('content-type') ?? 'image/jpeg');
    return '<img src="data:$type;base64,${_escape(data)}">';
  }
}

/// The page as it opens at its part called [anchor]. Without scripts only a
/// focus can scroll it there.
String htmlAt(String html, String anchor) {
  if (anchor.isEmpty) return html;
  final name = RegExp.escape(anchor);
  final target = RegExp(
    '<[a-zA-Z][^<>]*?\\s(?:id|name)\\s*=\\s*(["\'])$name\\1',
  ).firstMatch(html);
  if (target == null) return html;
  return html.replaceRange(
    target.end,
    target.end,
    ' tabindex="-1" autofocus="autofocus"',
  );
}
