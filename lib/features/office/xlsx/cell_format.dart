import 'dart:math';

import '../office_package.dart';
import 'formula.dart';
import 'workbook.dart';

enum FormatKind { general, number, percent, date, duration }

/// How a number is shown. Covers what tables use most; the rest looks general.
class CellFormat {
  const CellFormat({
    this.kind = FormatKind.general,
    this.decimals = 0,
    this.hasGroups = false,
    this.hasDate = false,
    this.hasTime = false,
    this.prefix = '',
    this.suffix = '',
    this.thousands = 0,
    this.countsMinutes = false,
  });

  /// From the number Excel gives to its built-in formats, or from a pattern.
  factory CellFormat.of(int id, String? pattern) =>
      _parse(pattern ?? _builtIn[id] ?? '');

  static const _builtIn = {
    1: '0', 2: '0.00', 3: '#,##0', 4: '#,##0.00', 9: '0%', 10: '0.00%', //
    14: 'd.m.y', 15: 'd.m.y', 16: 'd.m', 17: 'm.y', 18: 'h:mm', 19: 'h:mm:ss',
    20: 'h:mm', 21: 'h:mm:ss', 22: 'd.m.y h:mm', 37: '#,##0', 38: '#,##0',
    39: '#,##0.00', 40: '#,##0.00', 41: '#,##0', 42: '#,##0', 43: '#,##0.00',
    44: '#,##0.00', 45: 'mm:ss', 46: '[h]:mm:ss', 47: 'mm:ss',
  };

  static CellFormat _parse(String pattern) {
    final section = pattern.split(';').first;
    // "[h]:mm": hours or minutes that go past a day.
    final elapsed = RegExp(
      r'\[(h+|m+)\]',
      caseSensitive: false,
    ).firstMatch(section);
    if (elapsed != null) {
      return CellFormat(
        kind: FormatKind.duration,
        countsMinutes: elapsed[1]!.toLowerCase().startsWith('m'),
      );
    }
    final money = RegExp(r'\[\$([^\]-]*)[^\]]*\]').firstMatch(section);
    var plain = section
        .replaceAll(RegExp(r'\[[^\]]*\]'), '')
        .replaceAll(RegExp(r'"[^"]*"|\\.|_.|\*.'), '');
    if (plain.isEmpty || plain.toLowerCase().contains('general')) {
      return const CellFormat();
    }
    final lower = plain.toLowerCase();
    if (RegExp('[ymdhs]').hasMatch(lower)) {
      final hasTime = RegExp('[hs]').hasMatch(lower);
      return CellFormat(
        kind: FormatKind.date,
        hasTime: hasTime,
        hasDate: RegExp('[yd]').hasMatch(lower) || !hasTime,
      );
    }
    final digits = RegExp('[0#?]');
    // Fractions such as "# ?/?" are not made here.
    if (!digits.hasMatch(plain) ||
        RegExp(r'[0#?]\s*/\s*[0-9#?]').hasMatch(plain)) {
      return const CellFormat();
    }
    // Each comma after the last digit takes three digits away.
    final scale = RegExp(r'(?<=[0#?]),+(?![0#?,])').firstMatch(plain);
    if (scale != null) plain = plain.replaceRange(scale.start, scale.end, '');
    final point = plain.indexOf('.');
    final decimals = point < 0
        ? 0
        : RegExp('^[0#?]*').stringMatch(plain.substring(point + 1))!.length;
    final texts = RegExp('"([^"]*)"').allMatches(section);
    final first = section.indexOf(digits);
    return CellFormat(
      kind: plain.contains('%') ? FormatKind.percent : FormatKind.number,
      decimals: decimals,
      hasGroups: plain.contains(','),
      thousands: scale == null ? 0 : scale.end - scale.start,
      prefix: [
        if (money != null && money.start < first) '${money[1]} ',
        for (final text in texts)
          if (text.start < first) text[1]!,
      ].join(),
      suffix: [
        for (final text in texts)
          if (text.start > first) text[1]!,
        if (money != null && money.start > first) ' ${money[1]}',
      ].join(),
    );
  }

  final FormatKind kind;
  final int decimals;
  final bool hasGroups;
  final bool hasDate;
  final bool hasTime;
  final String prefix;
  final String suffix;

  /// How many times a number is divided by 1000 before it is shown.
  final int thousands;

  /// A duration of "[mm]:ss" and not of "[h]:mm".
  final bool countsMinutes;

  String show(Object? value, {bool from1904 = false}) => switch (value) {
    null => '',
    true => 'TRUE',
    false => 'FALSE',
    final num number => _showNumber(number, from1904),
    _ => '$value',
  };

  String _showNumber(num number, bool from1904) => switch (kind) {
    FormatKind.general => plainNumber(number),
    FormatKind.number =>
      '$prefix${_fixed(number / pow(1000, thousands))}$suffix',
    FormatKind.percent => '${_fixed(number * 100)}%',
    FormatKind.date => _showDate(number, from1904),
    FormatKind.duration => _showDuration(number),
  };

  String _showDuration(num number) {
    if (!(number.abs() <= 2958465)) return plainNumber(number);
    final seconds = (number.abs() * 86400).round();
    String two(int value) => value.toString().padLeft(2, '0');
    final time = countsMinutes
        ? '${seconds ~/ 60}:${two(seconds % 60)}'
        : [
            seconds ~/ 3600,
            two(seconds ~/ 60 % 60),
            if (seconds % 60 > 0) two(seconds % 60),
          ].join(':');
    return number < 0 ? '-$time' : time;
  }

  String _fixed(num number) {
    if (!number.isFinite || number.abs() >= 1e20) return '$number';
    final text = number.toStringAsFixed(decimals);
    if (!hasGroups) return text;
    return text.replaceFirstMapped(
      RegExp(r'\d+'),
      (match) => match[0]!.replaceAllMapped(
        RegExp(r'\d(?=(\d{3})+$)'),
        // A space that does not break the line.
        (digit) => '${digit[0]}\u00A0',
      ),
    );
  }

  String _showDate(num number, bool from1904) {
    if (number < 0 || number > 2958465) return plainNumber(number);
    final date = dateOf(number, from1904: from1904);
    String two(int value) => value.toString().padLeft(2, '0');
    return [
      if (hasDate) '${two(date.day)}.${two(date.month)}.${date.year}',
      if (hasTime)
        [
          two(date.hour),
          two(date.minute),
          if (date.second > 0) two(date.second),
        ].join(':'),
    ].join(' ');
  }
}

/// Without the noise of binary fractions, as Excel shows it.
String plainNumber(num number) {
  if (number is int || !number.isFinite) return '$number';
  if (number == number.roundToDouble() && number.abs() < 1e15) {
    return number.toStringAsFixed(0);
  }
  return '${double.parse(number.toStringAsPrecision(12))}';
}

DateTime _firstDay(bool from1904) =>
    from1904 ? DateTime.utc(1904) : DateTime.utc(1899, 12, 30);

DateTime dateOf(num number, {required bool from1904}) =>
    _firstDay(from1904).add(Duration(seconds: (number * 86400).round()));

/// Reads "28.12.2026", "28/12/2026" or "2026-12-28", also with a time.
double? parseDate(String text, {required bool from1904}) {
  final match = RegExp(
    r'^(?:(\d{1,2})[./](\d{1,2})[./](\d{4})|(\d{4})-(\d{1,2})-(\d{1,2}))'
    r'(?:\s+(\d{1,2}):(\d{2})(?::(\d{2}))?)?$',
  ).firstMatch(text.trim());
  if (match == null) return null;
  int part(int group, [int? other]) =>
      int.parse(match[group] ?? (other == null ? null : match[other]) ?? '0');
  final date = DateTime.utc(
    part(3, 4),
    part(2, 5),
    part(1, 6),
    part(7),
    part(8),
    part(9),
  );
  // DateTime turns 31.02 into 03.03.
  if (date.month != part(2, 5) || date.day != part(1, 6)) return null;
  return date.difference(_firstDay(from1904)).inSeconds / 86400;
}

final _time = RegExp(r'^(\d{1,6}):([0-5]\d)(?::([0-5]\d))?$');

/// Reads "19:00" or "19:00:30" as a part of a day. With [countsMinutes] the
/// first of two numbers are minutes.
double? parseTime(String text, {bool countsMinutes = false}) {
  final match = _time.firstMatch(text);
  if (match == null) return null;
  final [first, second, third] = [
    for (var group = 1; group <= 3; group++) int.parse(match[group] ?? '0'),
  ];
  final seconds = countsMinutes && match[3] == null
      ? first * 60 + second
      : first * 3600 + second * 60 + third;
  return seconds / 86400;
}

/// What the user typed into a cell.
class CellInput {
  const CellInput({this.value, this.formula});

  factory CellInput.parse(
    String text,
    Cell? old,
    CellFormat format, {
    required bool from1904,
  }) {
    final clean = xmlText(text);
    final typed = clean.trim();
    if (typed.isEmpty) return const CellInput();
    if (typed.length > 1 && typed.startsWith('=')) {
      final formula = typedFormula(typed.substring(1));
      return formula == null
          ? CellInput(value: clean)
          : CellInput(formula: formula);
    }
    final before = old?.formula == null ? old?.value : null;
    // A phone number or a code stays text.
    if (before is String && _isNumeric(before)) return CellInput(value: clean);
    if (format.kind == FormatKind.date) {
      final date = parseDate(typed, from1904: from1904);
      if (date != null) return CellInput(value: date);
    }
    final isTime =
        format.kind == FormatKind.duration ||
        format.kind == FormatKind.date && !format.hasDate;
    if (isTime) {
      final time = parseTime(typed, countsMinutes: format.countsMinutes);
      if (time != null) return CellInput(value: time);
    }
    if (typed.endsWith('%')) {
      final number = _parseNumber(typed.substring(0, typed.length - 1).trim());
      if (number != null) return CellInput(value: number / 100);
    }
    var number = _parseNumber(typed);
    // As in Excel, "20" in a percent cell is 20% and "0.2" is too.
    if (format.kind == FormatKind.percent &&
        number != null &&
        number.abs() >= 1) {
      number = number / 100;
    }
    return switch (typed.toUpperCase()) {
      'TRUE' => const CellInput(value: true),
      'FALSE' => const CellInput(value: false),
      _ => CellInput(value: number ?? clean),
    };
  }

  static bool _isNumeric(String text) =>
      RegExp(r'^\+?[\d\s()-]*\d$').hasMatch(text.trim());

  /// Not "007", and not more digits than Excel can keep.
  static num? _parseNumber(String text) {
    final number = text.replaceAll(RegExp(r'[\s\u00A0]'), '');
    final match = RegExp(r'^-?(\d+)([.,]\d+)?(?:[eE][+-]?\d+)?$')
        .firstMatch(number);
    if (match == null) return null;
    final whole = match[1]!;
    if (whole.length > 15 || (whole.length > 1 && whole.startsWith('0'))) {
      return null;
    }
    final value = num.parse(number.replaceFirst(',', '.'));
    // "1e999" has no number.
    return value.isFinite ? value : null;
  }

  final Object? value;
  final String? formula;
}
