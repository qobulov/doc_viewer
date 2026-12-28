import 'package:flutter/painting.dart';
import 'package:xml/xml.dart';

import 'office_package.dart';
import 'styled_text.dart';

/// The most common ones.
const namedColors = {
  'black': Color(0xFF000000),
  'white': Color(0xFFFFFFFF),
  'red': Color(0xFFFF0000),
  'green': Color(0xFF008000),
  'blue': Color(0xFF0000FF),
  'yellow': Color(0xFFFFFF00),
  'orange': Color(0xFFFFA500),
  'gray': Color(0xFF808080),
  'silver': Color(0xFFC0C0C0),
};

/// Turns the colors of a slide or of a text box, which are often names from its theme, into
/// real ones.
class ThemeColors {
  ThemeColors(XmlElement? theme, XmlElement? map) {
    final scheme = theme?.path(['themeElements', 'clrScheme']);
    for (final entry in scheme?.childElements ?? const <XmlElement>[]) {
      final color = entry.childElements.firstOrNull;
      final hex = color?.attribute('lastClr') ?? color?.attribute('val');
      final parsed = parseHexColor(hex);
      if (parsed != null) _theme[entry.name.local] = parsed;
    }
    for (final attribute in map?.attributes ?? const <XmlAttribute>[]) {
      _names[attribute.name.local] = attribute.value;
    }
  }

  final _theme = <String, Color>{};
  final _names = {'tx1': 'dk1', 'tx2': 'dk2', 'bg1': 'lt1', 'bg2': 'lt2'};

  /// The color inside an element such as "solidFill".
  Color? inside(XmlElement? parent) {
    final element = parent?.childElements.firstOrNull;
    if (element == null) return null;
    final name = element.attribute('val') ?? '';
    final color = switch (element.name.local) {
      'srgbClr' => parseHexColor(name),
      'prstClr' => namedColors[name],
      'sysClr' => parseHexColor(element.attribute('lastClr')),
      'schemeClr' => _theme[_names[name] ?? name],
      _ => null,
    };
    return color == null ? null : _adjust(color, element);
  }

  /// The fill of a shape: a gradient is shown in its first color.
  Color? fill(XmlElement? properties) =>
      inside(properties?.child('solidFill')) ??
      inside(properties?.path(['gradFill', 'gsLst', 'gs']));

  static Color _adjust(Color color, XmlElement element) {
    double? part(String name) {
      final value = element.child(name)?.number('val');
      return value == null ? null : value / 100000;
    }

    final hsl = HSLColor.fromColor(color);
    final lightness =
        hsl.lightness * (part('lumMod') ?? 1) + (part('lumOff') ?? 0);
    var result = hsl.withLightness(lightness.clamp(0, 1)).toColor();
    if (part('shade') case final shade?) {
      result = Color.lerp(const Color(0xFF000000), result, shade)!;
    }
    if (part('tint') case final tint?) {
      result = Color.lerp(const Color(0xFFFFFFFF), result, tint)!;
    }
    return result.withValues(alpha: part('alpha') ?? 1);
  }
}
