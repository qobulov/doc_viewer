import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

class DamagedOfficeFileException implements Exception {
  const DamagedOfficeFileException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// XML cannot hold control characters; they come with pasted text.
String xmlText(String text) => text.replaceAll(
  RegExp(r'[\x00-\x08\x0B\x0C\x0D\x0E-\x1F\uFFFE\uFFFF]'),
  '',
);

/// A DOCX, XLSX or PPTX file: a ZIP archive of XML parts. Parts that are not
/// asked for with [change] are written back as they were.
class OfficePackage {
  OfficePackage._(this._archive);

  static const _maxUnpackedBytes = 400 * 1024 * 1024;

  /// Slow for a large file; call it in an isolate.
  ///
  /// The [proof] is a part that every document of the kind has.
  static Future<OfficePackage> open(
    String path, {
    String proof = '[Content_Types].xml',
  }) async {
    final archive = ZipDecoder().decodeBytes(await File(path).readAsBytes());
    final size = archive.fold(0, (sum, file) => sum + file.size);
    if (size > _maxUnpackedBytes) {
      throw const DamagedOfficeFileException('The document is too large');
    }
    if (archive.find(proof) == null) {
      throw const DamagedOfficeFileException('This is no Office document');
    }
    return OfficePackage._(archive);
  }

  final Archive _archive;
  final _documents = <String, XmlDocument>{};
  final _changed = <String>{};
  final _removed = <String>{};

  Uint8List? bytes(String part) => _archive.find(part)?.readBytes();

  XmlDocument? xml(String part) {
    final known = _documents[part];
    if (known != null) return known;
    final content = bytes(part);
    if (content == null) return null;
    return _documents[part] = XmlDocument.parse(_decode(content));
  }

  static String _decode(Uint8List content) {
    final isUtf16 =
        content.length > 1 &&
        (content[0] == 0xFF && content[1] == 0xFE ||
            content[0] == 0xFE && content[1] == 0xFF);
    if (isUtf16) {
      throw const DamagedOfficeFileException('UTF-16 is not supported');
    }
    return utf8.decode(content);
  }

  /// The part to change; it is written again by [save].
  XmlDocument change(String part) {
    final document = xml(part);
    if (document == null) {
      throw DamagedOfficeFileException('There is no $part');
    }
    _changed.add(part);
    return document;
  }

  void remove(String part) => _removed.add(part);

  /// The parts that [part] uses, by the id it knows them by.
  Map<String, String> relations(String part) => {
    for (final relation in _relationElements(part))
      if (relation.getAttribute('TargetMode') != 'External')
        relation.getAttribute('Id') ?? '': _resolve(
          part,
          relation.getAttribute('Target') ?? '',
        ),
  };

  /// The first part of a type, such as "slideLayout", that [part] uses.
  String? related(String part, String type) =>
      allRelated(part, type).firstOrNull;

  /// All of them; a sheet may have more than one table.
  Iterable<String> allRelated(String part, String type) => [
    for (final relation in _relationElements(part))
      if (relation.getAttribute('Type')?.endsWith('/$type') ?? false)
        _resolve(part, relation.getAttribute('Target') ?? ''),
  ];

  static String relationsPart(String part) {
    final slash = part.lastIndexOf('/') + 1;
    return '${part.substring(0, slash)}_rels/${part.substring(slash)}.rels';
  }

  Iterable<XmlElement> _relationElements(String part) =>
      xml(relationsPart(part))?.rootElement.childElements ?? const [];

  static String _resolve(String part, String target) => target.startsWith('/')
      ? target.substring(1)
      : Uri.parse(part).resolve(target).path;

  Future<void> save(String target) async {
    final result = Archive();
    for (final file in _archive) {
      if (_removed.contains(file.name)) continue;
      result.add(
        _changed.contains(file.name)
            ? ArchiveFile.string(
                file.name,
                _documents[file.name]!.toXmlString(),
              )
            : file,
      );
    }
    await File(target).writeAsBytes(ZipEncoder().encodeBytes(result));
  }
}

/// Elements are found by their local name: programs choose the prefixes freely.
extension OfficeXml on XmlElement {
  XmlElement? child(String name) {
    for (final element in childElements) {
      if (element.name.local == name) return element;
    }
    return null;
  }

  XmlElement? path(List<String> names) {
    XmlElement? element = this;
    for (final name in names) {
      element = element?.child(name);
    }
    return element;
  }

  Iterable<XmlElement> childrenNamed(String name) =>
      childElements.where((element) => element.name.local == name);

  Iterable<XmlElement> descendantsNamed(String name) =>
      descendantElements.where((element) => element.name.local == name);

  /// An attribute with any prefix.
  String? attribute(String name) {
    for (final attribute in attributes) {
      if (attribute.name.local == name) return attribute.value;
    }
    return null;
  }

  int? number(String name) => int.tryParse(attribute(name) ?? '');
}
