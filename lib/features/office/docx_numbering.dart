import 'dart:math';

import 'package:xml/xml.dart';

import 'office_package.dart';

/// Works out the bullets and numbers of lists. Ask for the paragraphs in the
/// order of the document.
class DocxNumbering {
  DocxNumbering(OfficePackage package, String mainPart) {
    final part = package.related(mainPart, 'numbering');
    final root = part == null ? null : package.xml(part)?.rootElement;
    if (root == null) return;
    final lists = {
      for (final list in root.childrenNamed('abstractNum'))
        list.attribute('abstractNumId'): list,
    };
    for (final number in root.childrenNamed('num')) {
      final list = lists[number.child('abstractNumId')?.attribute('val')];
      if (list != null) _lists[number.attribute('numId') ?? ''] = list;
    }
  }

  final _lists = <String, XmlElement>{};
  final _counts = <XmlElement, List<int>>{};

  /// Null when the paragraph is not in a list. The indent is in twips.
  ({String marker, int? indent})? next(XmlElement? settings) {
    final list = _lists[settings?.child('numId')?.attribute('val')];
    if (list == null) return null;
    final level = (settings?.child('ilvl')?.number('val') ?? 0).clamp(0, 8);
    final levels = {
      for (final element in list.childrenNamed('lvl'))
        element.number('ilvl') ?? 0: element,
    };
    final counts = _counts.putIfAbsent(list, () => List.filled(9, 0));
    final start = levels[level]?.child('start')?.number('val') ?? 1;
    counts[level] = max(counts[level] + 1, start);
    counts.fillRange(level + 1, 9, 0);
    return (
      marker: _marker(levels, level, counts),
      indent: levels[level]?.path(['pPr', 'ind'])?.number('left'),
    );
  }

  static String _marker(
    Map<int, XmlElement> levels,
    int level,
    List<int> counts,
  ) {
    final format = levels[level]?.child('numFmt')?.attribute('val');
    if (format == 'none') return '';
    // The real sign is often from a symbol font that is not on the phone.
    if (format == 'bullet' || format == null) return '•';
    final text = levels[level]?.child('lvlText')?.attribute('val') ?? '';
    return text.replaceAllMapped(RegExp(r'%(\d)'), (match) {
      final index = int.parse(match[1]!) - 1;
      if (index < 0 || index > 8) return '';
      final other = levels[index]?.child('numFmt')?.attribute('val');
      return formatNumber(max(1, counts[index]), other);
    });
  }
}

String formatNumber(int number, String? format) => switch (format) {
  'lowerLetter' => _letters(number),
  'upperLetter' => _letters(number).toUpperCase(),
  'lowerRoman' => _roman(number),
  'upperRoman' => _roman(number).toUpperCase(),
  _ => '$number',
};

String _letters(int number) =>
    String.fromCharCode(0x61 + (number - 1) % 26) * ((number - 1) ~/ 26 + 1);

String _roman(int number) {
  const signs = {
    1000: 'm', 900: 'cm', 500: 'd', 400: 'cd', 100: 'c', 90: 'xc', //
    50: 'l', 40: 'xl', 10: 'x', 9: 'ix', 5: 'v', 4: 'iv', 1: 'i',
  };
  var rest = number;
  final result = StringBuffer();
  for (final MapEntry(key: value, value: sign) in signs.entries) {
    while (rest >= value) {
      result.write(sign);
      rest -= value;
    }
  }
  return result.toString();
}
