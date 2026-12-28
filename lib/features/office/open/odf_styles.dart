import 'package:flutter/painting.dart';
import 'package:xml/xml.dart';

import '../office_package.dart';
import '../styled_text.dart';

/// "2.54cm" in points; null when it is no length.
double? odfLength(String? text) {
  final match = RegExp(r'^(-?[\d.]+)(cm|mm|in|pt|px|pc)$')
      .firstMatch(text ?? '');
  final number = double.tryParse(match?[1] ?? '');
  if (number == null) return null;
  return number *
      switch (match![2]) {
        'cm' => 72 / 2.54,
        'mm' => 72 / 25.4,
        'in' => 72,
        'px' => 0.75,
        'pc' => 12,
        _ => 1,
      };
}

Color? odfColor(String? text) => text == null || !text.startsWith('#')
    ? null
    : parseHexColor(text.substring(1));

/// The styles of an OpenDocument file, from both of its style lists.
class OdfStyles {
  OdfStyles(OfficePackage package) {
    for (final part in const ['styles.xml', 'content.xml']) {
      final root = package.xml(part)?.rootElement;
      if (root == null) continue;
      for (final list in const ['styles', 'automatic-styles']) {
        for (final style
            in root.child(list)?.childElements ?? const <XmlElement>[]) {
          final family = style.attribute('family') ?? style.name.local;
          // The document may use the same automatic name as its header.
          _styles['$family/${style.attribute('name') ?? ''}'] = style;
        }
      }
    }
  }

  final _styles = <String, XmlElement>{};
  final _looks = <String, RunLook>{};

  XmlElement? named(String family, String? name) => _styles['$family/$name'];

  /// The style, then the ones it is based on, then the default.
  Iterable<XmlElement> _chain(String family, String? name) sync* {
    final seen = <XmlElement>{};
    var style = named(family, name);
    while (style != null && seen.add(style)) {
      yield style;
      style = named(family, style.attribute('parent-style-name'));
    }
    if (named(family, '') case final usual?) yield usual;
  }

  /// A setting such as "text-properties" / "font-size", the nearest first.
  String? setting(String family, String? name, String group, String key) {
    for (final style in _chain(family, name)) {
      final value = style.child(group)?.attribute(key);
      if (value != null) return value;
    }
    return null;
  }

  RunLook look(String family, String? name) =>
      _looks['$family/$name'] ??= _readLook(family, name);

  RunLook _readLook(String family, String? name) {
    var look = const RunLook();
    for (final style in _chain(family, name).toList().reversed) {
      final text = style.child('text-properties');
      if (text == null) continue;
      look = look.under(_lookOf(text, look.size));
    }
    return look;
  }

  static RunLook _lookOf(XmlElement text, double? sizeBelow) {
    bool? isSet(String name, String none) {
      final value = text.attribute(name);
      return value == null ? null : value != none;
    }

    final size = text.attribute('font-size');
    final weight = text.attribute('font-weight');
    return RunLook(
      bold: weight == null
          ? null
          : weight == 'bold' || (int.tryParse(weight) ?? 400) >= 600,
      italic: isSet('font-style', 'normal'),
      underline: isSet('text-underline-style', 'none'),
      strike: isSet('text-line-through-style', 'none'),
      size: size != null && size.endsWith('%')
          ? (sizeBelow ?? 12) *
                (double.tryParse(size.replaceFirst('%', '')) ?? 100) /
                100
          : odfLength(size),
      color: odfColor(text.attribute('color')),
    );
  }

  TextAlign align(String family, String? name) =>
      switch (setting(family, name, 'paragraph-properties', 'text-align')) {
        'center' => TextAlign.center,
        'end' || 'right' => TextAlign.right,
        'justify' => TextAlign.justify,
        _ => TextAlign.start,
      };
}
