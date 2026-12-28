import 'dart:isolate';
import 'dart:math';

import 'package:xml/xml.dart';

import 'office_package.dart';

/// How a line break inside a paragraph is shown; "\n" starts a new paragraph.
const lineBreak = '\u2028';

const _containers = {
  'r',
  'fld',
  'fldSimple',
  'hyperlink',
  'ins',
  'smartTag',
  'sdt',
  'sdtContent',
};
const _properties = {'pPr', 'rPr', 'sdtPr', 'endParaRPr'};

/// The smallest change that turns one text into another.
class TextChange {
  factory TextChange(String before, String after) {
    final shorter = min(before.length, after.length);
    var start = 0;
    while (start < shorter &&
        before.codeUnitAt(start) == after.codeUnitAt(start)) {
      start++;
    }
    if (start > 0 && _isFirstHalf(before.codeUnitAt(start - 1))) start--;
    var same = 0;
    while (same < shorter - start &&
        before.codeUnitAt(before.length - same - 1) ==
            after.codeUnitAt(after.length - same - 1)) {
      same++;
    }
    if (same > 0 && _isSecondHalf(before.codeUnitAt(before.length - same))) {
      same--;
    }
    return TextChange._(
      start,
      before.length - same,
      after.substring(start, after.length - same),
    );
  }

  const TextChange._(this.start, this.end, this.inserted);

  /// An emoji is two units that must stay together.
  static bool _isFirstHalf(int unit) => unit & 0xFC00 == 0xD800;
  static bool _isSecondHalf(int unit) => unit & 0xFC00 == 0xDC00;

  /// The part of the old text that is replaced.
  final int start;
  final int end;
  final String inserted;

  /// Applies the change to pieces of the old text. The new text goes to the
  /// piece it replaces or continues, or else to the piece after it.
  List<String> applyTo(List<String> pieces, {Set<int> fixed = const {}}) {
    final result = [...pieces];
    final starts = <int>[];
    var position = 0;
    for (final piece in pieces) {
      starts.add(position);
      position += piece.length;
    }
    int cut(int index, int place) =>
        (place - starts[index]).clamp(0, pieces[index].length);
    final host = _host(pieces, starts, fixed);
    for (var i = 0; i < pieces.length; i++) {
      final piece = pieces[i];
      result[i] =
          piece.substring(0, cut(i, start)) +
          (i == host ? inserted : '') +
          piece.substring(cut(i, end));
    }
    return result;
  }

  /// Null when only [fixed] pieces are around the change.
  int? host(List<String> pieces, Set<int> fixed) {
    final starts = <int>[];
    var position = 0;
    for (final piece in pieces) {
      starts.add(position);
      position += piece.length;
    }
    return _host(pieces, starts, fixed);
  }

  int? _host(List<String> pieces, List<int> starts, Set<int> fixed) {
    int? find(bool Function(int start, int end) test) {
      for (var i = 0; i < pieces.length; i++) {
        final isHere = test(starts[i], starts[i] + pieces[i].length);
        if (!fixed.contains(i) && isHere) return i;
      }
      return null;
    }

    return find((from, to) => from < end && to > start) ??
        find((from, to) => to == start && from < to) ??
        find((from, to) => from <= start && to >= start);
  }
}

/// The nodes of a paragraph that hold its text: "t", "tab" and "br". The same
/// for Word ("w:") and PowerPoint ("a:").
List<XmlElement> textNodes(XmlElement paragraph) {
  final nodes = <XmlElement>[];
  void visit(XmlElement parent) {
    for (final element in parent.childElements) {
      final name = element.name.local;
      if (name == 't' || (name == 'tab' && parent.name.local == 'r')) {
        nodes.add(element);
      } else if (name == 'br' || name == 'cr') {
        // Page and column breaks are no text and stay where they are.
        if (element.attribute('type') == null) nodes.add(element);
      } else if (_containers.contains(name)) {
        visit(element);
      }
    }
  }

  visit(paragraph);
  return nodes;
}

String nodeText(XmlElement node) => switch (node.name.local) {
  't' => node.innerText,
  'tab' => '\t',
  _ => lineBreak,
};

String paragraphText(XmlElement paragraph) =>
    textNodes(paragraph).map(nodeText).join();

/// Changes the text and keeps the look of the rest. Each "\n" in [text] starts
/// a new paragraph of the same kind.
void setParagraphText(XmlElement paragraph, String text) {
  final nodes = textNodes(paragraph);
  final pieces = [for (final node in nodes) nodeText(node)];
  final clean = xmlText(text);
  final before = pieces.join();
  if (clean == before) return;
  final change = TextChange(before, clean);
  final fixed = {
    for (final (index, node) in nodes.indexed)
      if (node.name.local != 't') index,
  };
  final host = change.host(pieces, fixed);
  final after = change.applyTo(pieces, fixed: fixed);
  for (final (index, node) in nodes.indexed) {
    if (after[index] == pieces[index]) continue;
    fixed.contains(index) ? node.remove() : _setText(node, after[index]);
  }
  if (host == null && change.inserted.isNotEmpty) {
    _setText(_newTextNode(paragraph, nodes, pieces, change), change.inserted);
  }
  _splitParagraphs(paragraph);
}

XmlElement _element(String prefix, String name) =>
    XmlElement(XmlName.parts(name, prefix: prefix));

String _prefixOf(XmlElement element) => element.name.prefix ?? '';

void _setText(XmlElement node, String text) {
  final prefix = _prefixOf(node);
  if (prefix == 'a' || !text.contains('\t')) {
    _fill(node, text);
    return;
  }
  // Word keeps a tab as an element of its own.
  final parts = text.split('\t');
  _fill(node, parts.first);
  var last = node;
  for (final part in parts.skip(1)) {
    final tab = _element(prefix, 'tab');
    final next = _element(prefix, 't');
    _fill(next, part);
    _insertAfter(last, [tab, next]);
    last = next;
  }
}

void _fill(XmlElement node, String text) {
  node.innerText = text;
  if (_prefixOf(node) == 'a') return;
  // Without this Word drops spaces at the ends.
  node.setAttribute('xml:space', 'preserve');
}

void _insertAfter(XmlElement node, List<XmlElement> added) {
  final siblings = node.parent!.children;
  siblings.insertAll(siblings.indexOf(node) + 1, added);
}

/// A place for text in an empty paragraph, or between a tab and a break.
XmlElement _newTextNode(
  XmlElement paragraph,
  List<XmlElement> nodes,
  List<String> pieces,
  TextChange change,
) {
  final prefix = _prefixOf(paragraph);
  XmlElement? previous;
  var position = 0;
  for (final (index, node) in nodes.indexed) {
    position += pieces[index].length;
    if (position <= change.start && node.parent != null) previous = node;
  }
  final text = _element(prefix, 't');
  if (previous != null && previous.parentElement?.name.local == 'r') {
    _insertAfter(previous, [text]);
    return text;
  }
  final run = _element(prefix, 'r');
  final look = _lookForNewRun(paragraph, previous);
  if (look != null) run.children.add(look);
  run.children.add(text);
  if (previous != null) {
    _insertAfter(previous, [run]);
    return text;
  }
  final end = paragraph.child('endParaRPr');
  final first = nodes.isEmpty || nodes.first.parent == null
      ? null
      : _topIn(paragraph, nodes.first);
  final next = first ?? end;
  next == null
      ? paragraph.children.add(run)
      : paragraph.children.insert(paragraph.children.indexOf(next), run);
  return text;
}

XmlElement? _lookForNewRun(XmlElement paragraph, XmlElement? previous) {
  final source =
      previous?.child('rPr') ??
      paragraph.path(['pPr', 'rPr']) ??
      paragraph.child('endParaRPr');
  if (source == null) return null;
  final look = _element(_prefixOf(paragraph), 'rPr');
  for (final attribute in source.attributes) {
    look.attributes.add(attribute.copy());
  }
  for (final child in source.children) {
    look.children.add(child.copy());
  }
  return look;
}

XmlElement _topIn(XmlElement paragraph, XmlElement node) {
  var top = node;
  while (top.parentElement != paragraph) {
    top = top.parentElement!;
  }
  return top;
}

void _splitParagraphs(XmlElement paragraph) {
  var current = paragraph;
  while (true) {
    final nodes = textNodes(current);
    final index = nodes.indexWhere(
      (node) => node.name.local == 't' && node.innerText.contains('\n'),
    );
    if (index < 0) return;
    final text = nodes[index].innerText;
    final place = text.indexOf('\n');
    final next = current.copy();
    final nextNode = textNodes(next)[index];
    _fill(nodes[index], text.substring(0, place));
    _removeSiblings(nodes[index], current, after: true);
    _fill(nextNode, text.substring(place + 1));
    _removeSiblings(nextNode, next, after: false);
    // The settings of a section belong to its last paragraph, and Word wants
    // its paragraph ids to be different.
    current.child('pPr')?.child('sectPr')?.remove();
    next.attributes.removeWhere(
      (attribute) => {'paraId', 'textId'}.contains(attribute.name.local),
    );
    _insertAfter(current, [next]);
    current = next;
  }
}

/// Removes everything before or after [node], up to [paragraph].
void _removeSiblings(
  XmlElement node,
  XmlElement paragraph, {
  required bool after,
}) {
  for (var at = node; at != paragraph; at = at.parentElement!) {
    final siblings = at.parent!.children;
    final index = siblings.indexOf(at);
    final gone = after
        ? siblings.sublist(index + 1)
        : siblings.sublist(0, index);
    for (final sibling in gone) {
      final isProperty =
          sibling is XmlElement && _properties.contains(sibling.name.local);
      if (!isProperty) sibling.remove();
    }
  }
}

/// All paragraphs of a part in document order. The numbers in this list are
/// what an edit refers to.
List<XmlElement> paragraphsOf(XmlDocument document) => [
  for (final element in document.descendantElements)
    if (element.name.local == 'p' &&
        (element.name.prefix == 'w' || element.name.prefix == 'a'))
      element,
];

String paragraphId(String part, int number) => '$part#$number';

/// Writes [source] with the texts of some paragraphs changed.
Future<void> writeParagraphs({
  required String source,
  required String target,
  required Map<String, String> texts,
}) => Isolate.run(() async {
  final package = await OfficePackage.open(source);
  final byPart = <String, Map<int, String>>{};
  for (final MapEntry(key: id, value: text) in texts.entries) {
    final [part, number] = id.split('#');
    byPart.putIfAbsent(part, () => {})[int.parse(number)] = text;
  }
  for (final MapEntry(key: part, value: changes) in byPart.entries) {
    final paragraphs = paragraphsOf(package.change(part));
    for (final MapEntry(key: number, value: text) in changes.entries) {
      setParagraphText(paragraphs[number], text);
      // A text box is there once more for Word 2007, with the old text.
      for (final parent in paragraphs[number].ancestorElements) {
        if (parent.name.local != 'AlternateContent') continue;
        parent.child('Fallback')?.remove();
      }
    }
  }
  await package.save(target);
});
