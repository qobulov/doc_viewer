import 'package:flutter/material.dart';

import 'paragraph_text.dart';

/// The look of a run of text; null means "as in the style below".
class RunLook {
  const RunLook({
    this.bold,
    this.italic,
    this.underline,
    this.strike,
    this.size,
    this.color,
  });

  final bool? bold;
  final bool? italic;
  final bool? underline;
  final bool? strike;

  /// In points.
  final double? size;
  final Color? color;

  /// This look with everything that [top] sets on it.
  RunLook under(RunLook top) => RunLook(
    bold: top.bold ?? bold,
    italic: top.italic ?? italic,
    underline: top.underline ?? underline,
    strike: top.strike ?? strike,
    size: top.size ?? size,
    color: top.color ?? color,
  );

  TextStyle style(double scale, {bool isNight = false}) => TextStyle(
    color: pageColor(color ?? Colors.black, isNight: isNight),
    fontSize: (size ?? 11) * scale,
    height: 1.2,
    fontWeight: bold ?? false ? FontWeight.bold : FontWeight.normal,
    fontStyle: italic ?? false ? FontStyle.italic : FontStyle.normal,
    decoration: TextDecoration.combine([
      if (underline ?? false) TextDecoration.underline,
      if (strike ?? false) TextDecoration.lineThrough,
    ]),
  );
}

class StyledParagraph {
  const StyledParagraph({
    required this.id,
    required this.pieces,
    required this.looks,
    this.align = TextAlign.start,
    this.indent = 0,
    this.marker = '',
    this.emptyLook = const RunLook(),
  });

  /// Null when the text cannot be changed.
  final String? id;
  final List<String> pieces;

  /// One for each piece.
  final List<RunLook> looks;
  final TextAlign align;

  /// In points.
  final double indent;

  /// The bullet or number before the text.
  final String marker;

  /// How text looks that is typed into the empty paragraph.
  final RunLook emptyLook;

  String get text => pieces.join();

  RunLook get firstLook => looks.firstOrNull ?? emptyLook;

  /// The paragraph as it will look with [text], before it is saved. The parts
  /// that match [pattern] are marked.
  TextSpan spans(
    String text,
    double scale, {
    RegExp? pattern,
    bool isCurrent = false,
    bool isNight = false,
  }) {
    final parts = pieces.isEmpty
        ? [text]
        : TextChange(this.text, text).applyTo(pieces);
    final matches = pattern == null ? null : [...pattern.allMatches(text)];
    var start = 0;
    final spans = <TextSpan>[];
    for (final (index, part) in parts.indexed) {
      final look = pieces.isEmpty ? emptyLook : looks[index];
      final style = look.style(scale, isNight: isNight);
      if (matches == null || matches.isEmpty) {
        spans.add(TextSpan(text: part, style: style));
        continue;
      }
      final marked = style.copyWith(
        color: Colors.black,
        backgroundColor: isCurrent ? currentMatchColor : matchColor,
      );
      for (final (:text, :isMatch) in _cut(part, start, matches)) {
        spans.add(TextSpan(text: text, style: isMatch ? marked : style));
      }
      start += part.length;
    }
    return TextSpan(children: spans);
  }

  /// Cuts a part of the text that begins at [start] where matches begin or end.
  static Iterable<({String text, bool isMatch})> _cut(
    String part,
    int start,
    List<RegExpMatch> matches,
  ) sync* {
    var done = 0;
    for (final match in matches) {
      final from = (match.start - start).clamp(done, part.length);
      final to = (match.end - start).clamp(from, part.length);
      if (from == to) continue;
      yield (text: part.substring(done, from), isMatch: false);
      yield (text: part.substring(from, to), isMatch: true);
      done = to;
    }
    yield (text: part.substring(done), isMatch: false);
  }
}

/// On a white page, with black text.
const matchColor = Color(0xFFFFECB3);
const currentMatchColor = Color(0xFFFFB74D);

/// A color of a white page as it is on a dark one: light and dark change
/// places and the hue stays, so that a red text is still red.
Color pageColor(Color color, {required bool isNight}) {
  if (!isNight) return color;
  final r = 1 - color.r, g = 1 - color.g, b = 1 - color.b;
  // Turns the hue, which the line above has turned, back.
  double soft(double value) => 0.09 + value.clamp(0, 1) * 0.78;
  return Color.from(
    alpha: color.a,
    red: soft(-0.574 * r + 1.430 * g + 0.144 * b),
    green: soft(0.426 * r + 0.430 * g + 0.144 * b),
    blue: soft(0.426 * r + 1.430 * g - 0.856 * b),
  );
}

Color? parseHexColor(String? hex) {
  final value = int.tryParse(hex ?? '', radix: 16);
  return hex?.length != 6 || value == null ? null : Color(0xFF000000 | value);
}
