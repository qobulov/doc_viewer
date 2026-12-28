import 'dart:math';

import 'cell_reference.dart';
import 'workbook.dart';

/// The formula uses something this app cannot calculate.
class UnknownFormulaException implements Exception {}

/// Where a formula gets the values of other cells from.
abstract interface class CellSource {
  int? sheetNamed(String name);

  /// The number of rows and columns that have cells.
  ({int rows, int columns}) sizeOf(int sheet);

  Object? valueAt(CellPlace place);
}

typedef AreaReference = ({int sheet, CellRange range});

/// A typed formula as a file keeps it: some languages write ";" between the
/// arguments. Null when it is no formula, which would damage the file.
String? typedFormula(String text) {
  final formula = text.replaceAllMapped(
    RegExp('"[^"]*"|\'[^\']*\'|;'),
    (match) => match[0] == ';' ? ',' : match[0]!,
  );
  try {
    Formula.parse(formula, 0, const _NoCells());
  } on FormatException {
    return null;
  }
  return formula;
}

/// Enough to tell whether a text is a formula.
class _NoCells implements CellSource {
  const _NoCells();

  @override
  int? sheetNamed(String name) => null;

  @override
  ({int rows, int columns}) sizeOf(int sheet) => (rows: 0, columns: 0);

  @override
  Object? valueAt(CellPlace place) => null;
}

/// A formula that has been read. Its text is without the "=" at the start.
class Formula {
  Formula._(this._root, this.areas, {required this.hasNames});

  /// Throws a [FormatException] when the text is no formula.
  factory Formula.parse(String text, int sheet, CellSource source) {
    final parser = _Parser(text, sheet, source);
    final root = parser.parse();
    return Formula._(root, parser.areas, hasNames: parser.hasNames);
  }

  final _Node _root;

  /// The cells it depends on.
  final List<AreaReference> areas;

  /// Uses names or sheets that are not known here, so [areas] is not complete.
  final bool hasNames;

  Object? calculate(CellSource source) {
    final result = _single(_root(source));
    if (result is num && !result.isFinite) return _notANumber;
    // Excel shows 0 for a formula that points to an empty cell.
    return result ?? 0;
  }
}

/// A calculated part: a value or, for an area, an [_Area].
typedef _Node = Object? Function(CellSource source);

/// What a formula points to. Functions leave out its empty cells and texts,
/// but not those that are typed into the formula itself.
abstract interface class _Reference {
  Iterable<Object?> values(CellSource source);
}

class _Cell implements _Reference {
  const _Cell(this.value);

  final Object? value;

  @override
  Iterable<Object?> values(CellSource source) => [value];
}

class _Area implements _Reference {
  const _Area(this.reference);

  final AreaReference reference;

  @override
  Iterable<Object?> values(CellSource source) sync* {
    final (:sheet, :range) = reference;
    final size = source.sizeOf(sheet);
    for (var row = range.top; row <= min(range.bottom, size.rows - 1); row++) {
      final last = min(range.right, size.columns - 1);
      for (var column = range.left; column <= last; column++) {
        yield source.valueAt((sheet: sheet, row: row, column: column));
      }
    }
  }
}

Object? _single(Object? value) {
  if (value is _Area) throw UnknownFormulaException();
  return value is _Cell ? value.value : value;
}

const _notANumber = CellError('#NUM!');

/// Without an end such as "Infinity", which a file cannot hold.
num _finite(double result) {
  if (!result.isFinite) throw const _ErrorResult(_notANumber);
  final isWhole =
      result == result.roundToDouble() && result.abs() <= 9007199254740992;
  return isWhole ? result.toInt() : result;
}

/// An error in a cell makes the whole formula an error.
class _ErrorResult implements Exception {
  const _ErrorResult(this.error);

  final CellError error;
}

num _number(Object? value) => switch (_single(value)) {
  null => 0,
  final num number => number,
  final bool flag => flag ? 1 : 0,
  final CellError error => throw _ErrorResult(error),
  final String text =>
    num.tryParse(text.trim()) ?? (throw const _ErrorResult(CellError.value)),
  _ => throw UnknownFormulaException(),
};

bool _flag(Object? value) {
  final single = _single(value);
  if (single is String) throw const _ErrorResult(CellError.value);
  return _number(single) != 0;
}

String _textOf(Object? value) => switch (_single(value)) {
  null => '',
  true => 'TRUE',
  false => 'FALSE',
  final CellError error => throw _ErrorResult(error),
  final num number => _numberText(number),
  final other => '$other',
};

String _numberText(num number) =>
    number == number.roundToDouble() && number.abs() < 1e15
    ? number.toStringAsFixed(0)
    : '${double.parse(number.toStringAsPrecision(15))}';

class _Token {
  const _Token(this.kind, this.text);

  /// "number", "text", "name", "error" or "sign".
  final String kind;
  final String text;
}

final _tokens = RegExp(
  r'\s+'
  r'|(\d+\.?\d*(?:[eE][+-]?\d+)?|\.\d+)' // 1 number
  r'|"((?:[^"]|"")*)"' // 2 text
  r'|(#[A-Z/0!?]+)' // 3 error
  r"|((?:'(?:[^']|'')+'|[\p{L}_][\p{L}\d_.]*)!)?" // 4 sheet
  r'([$\p{L}_\\][$\p{L}\d_.\\]*)' // 5 name or cell
  r'|(<=|>=|<>|[-+*/^&=<>%(),:;])', // 6 sign
  unicode: true,
);

class _Parser {
  _Parser(String text, this._sheet, this._source) {
    var place = 0;
    while (place < text.length) {
      final match = _tokens.matchAsPrefix(text, place);
      if (match == null || match.end == place) {
        throw FormatException('Not a formula', text, place);
      }
      place = match.end;
      _add(match as RegExpMatch);
    }
  }

  final int _sheet;
  final CellSource _source;
  final _list = <_Token>[];
  final areas = <AreaReference>[];
  bool hasNames = false;
  int _at = 0;

  void _add(RegExpMatch match) {
    if (match[1] case final number?) {
      _list.add(_Token('number', number));
    } else if (match[2] case final text?) {
      _list.add(_Token('text', text.replaceAll('""', '"')));
    } else if (match[3] case final error?) {
      _list.add(_Token('error', error));
    } else if (match[5] case final name?) {
      _list.add(_Token('name', '${match[4] ?? ''}$name'));
    } else if (match[6] case final sign?) {
      _list.add(_Token('sign', sign == ';' ? ',' : sign));
    }
  }

  _Token? get _next => _at < _list.length ? _list[_at] : null;

  bool _take(String sign) {
    if (_next?.kind != 'sign' || _next!.text != sign) return false;
    _at++;
    return true;
  }

  void _expect(String sign) {
    if (!_take(sign)) throw FormatException('Expected $sign');
  }

  _Node parse() {
    final node = _comparison();
    if (_next != null) throw FormatException('Unexpected ${_next!.text}');
    return (source) {
      try {
        return node(source);
      } on _ErrorResult catch (result) {
        return result.error;
      }
    };
  }

  /// Signs of one level, from left to right.
  _Node _chain(
    _Node Function() part,
    Map<String, Object? Function(Object? left, Object? right)> signs,
  ) {
    var left = part();
    while (_next?.kind == 'sign' && signs.containsKey(_next!.text)) {
      final apply = signs[_list[_at++].text]!;
      final before = left;
      final right = part();
      left = (source) => apply(before(source), right(source));
    }
    return left;
  }

  _Node _comparison() => _chain(_joined, {
    '=': (a, b) => _compare(a, b) == 0,
    '<>': (a, b) => _compare(a, b) != 0,
    '<': (a, b) => _compare(a, b) < 0,
    '>': (a, b) => _compare(a, b) > 0,
    '<=': (a, b) => _compare(a, b) <= 0,
    '>=': (a, b) => _compare(a, b) >= 0,
  });

  _Node _joined() =>
      _chain(_sum, {'&': (a, b) => '${_textOf(a)}${_textOf(b)}'});

  _Node _sum() => _chain(_product, {
    '+': (a, b) => _number(a) + _number(b),
    '-': (a, b) => _number(a) - _number(b),
  });

  _Node _product() => _chain(_power, {
    // Large whole numbers would start again from below zero.
    '*': (a, b) => _finite(_number(a).toDouble() * _number(b)),
    '/': (a, b) {
      final divisor = _number(b);
      if (divisor == 0) throw const _ErrorResult(CellError.divisionByZero);
      return _number(a) / divisor;
    },
  });

  _Node _power() => _chain(_signed, {
    '^': (a, b) => _finite(pow(_number(a).toDouble(), _number(b)).toDouble()),
  });

  /// In Excel the minus is stronger than the power: -2^2 is 4.
  _Node _signed() {
    if (_take('-')) {
      final value = _signed();
      return (source) => -_number(value(source));
    }
    if (_take('+')) return _signed();
    var value = _value();
    while (_take('%')) {
      final before = value;
      value = (source) => _number(before(source)) / 100;
    }
    return value;
  }

  static int _compare(Object? left, Object? right) {
    final a = _single(left);
    final b = _single(right);
    if (a is CellError) throw _ErrorResult(a);
    if (b is CellError) throw _ErrorResult(b);
    int rank(Object? value) => switch (value) {
      String() => 1,
      bool() => 2,
      _ => 0,
    };
    // An empty cell is like 0 and like an empty text.
    if (a == null && b is String) return ''.compareTo(b);
    if (b == null && a is String) return a.compareTo('');
    if (a is String && b is String) {
      return a.toLowerCase().compareTo(b.toLowerCase());
    }
    final byKind = rank(a).compareTo(rank(b));
    return byKind != 0 && a != null && b != null
        ? byKind
        : _number(a).compareTo(_number(b));
  }

  _Node _value() {
    final token = _next;
    if (token == null) throw const FormatException('The formula is not ready');
    _at++;
    switch (token.kind) {
      case 'number':
        if (_next?.kind == 'sign' && _next!.text == ':') return _wholeRows();
        final number = num.parse(token.text);
        return (_) => number;
      case 'text':
        return (_) => token.text;
      case 'error':
        return (_) => throw _ErrorResult(CellError(token.text));
      case 'name':
        return _take('(') ? _call(token.text) : _named(token.text);
    }
    if (token.text != '(') throw FormatException('Unexpected ${token.text}');
    final inner = _comparison();
    _expect(')');
    return inner;
  }

  // --- Cells ---

  /// "1:5", which Excel can calculate and this app cannot.
  _Node _wholeRows() {
    _lastCorner();
    hasNames = true;
    return (_) => throw UnknownFormulaException();
  }

  _Node _named(String name) {
    final upper = name.toUpperCase();
    if (upper == 'TRUE') return (_) => true;
    if (upper == 'FALSE') return (_) => false;
    final split = name.lastIndexOf('!');
    final sheet = split < 0
        ? _sheet
        : _source.sheetNamed(_unquote(name.substring(0, split)));
    final first = _corner(name.substring(split + 1));
    final isArea = _next?.kind == 'sign' && _next!.text == ':';
    final last = isArea ? _lastCorner() : first;
    final isWholeColumn = first?.row == null;
    if (sheet == null ||
        first == null ||
        last == null ||
        (isWholeColumn && !isArea) ||
        isWholeColumn != (last.row == null)) {
      hasNames = true;
      return (_) => throw UnknownFormulaException();
    }
    final reference = (
      sheet: sheet,
      range: (
        top: min(first.row ?? 0, last.row ?? 0),
        left: min(first.column, last.column),
        bottom: max(first.row ?? 1 << 20, last.row ?? 1 << 20),
        right: max(first.column, last.column),
      ),
    );
    areas.add(reference);
    if (isArea) return (_) => _Area(reference);
    final place = (sheet: sheet, row: first.row!, column: first.column);
    return (source) => _Cell(source.valueAt(place));
  }

  ({int? row, int column})? _lastCorner() {
    _at++;
    final token = _next;
    if (token?.kind != 'name' && token?.kind != 'number') {
      throw const FormatException('Not an area');
    }
    _at++;
    return _corner(token!.text);
  }

  static String _unquote(String name) => name.startsWith("'")
      ? name.substring(1, name.length - 1).replaceAll("''", "'")
      : name;

  /// A cell such as "$B5", or a column such as "B".
  static ({int? row, int column})? _corner(String text) {
    final cell = parseCellName(text);
    if (cell != null) return (row: cell.row, column: cell.column);
    final column = RegExp(r'^\$?([A-Za-z]{1,3})$').firstMatch(text);
    return column == null
        ? null
        : (row: null, column: columnNumber(column[1]!));
  }

  // --- Functions ---

  _Node _call(String name) {
    final arguments = <_Node>[];
    if (!_take(')')) {
      do {
        final isEmpty =
            _next?.kind == 'sign' && (_next!.text == ',' || _next!.text == ')');
        arguments.add(isEmpty ? (_) => null : _comparison());
      } while (_take(','));
      _expect(')');
    }
    final function = _functions[name.toUpperCase()];
    if (function == null) return (_) => throw UnknownFormulaException();
    return (source) => function(source, arguments);
  }
}

typedef _Function = Object? Function(CellSource source, List<_Node> arguments);

/// The numbers in the arguments; text and empty cells in areas do not count.
Iterable<num> _numbers(CellSource source, List<_Node> arguments) sync* {
  for (final argument in arguments) {
    final value = argument(source);
    if (value is! _Reference) {
      yield _number(value);
      continue;
    }
    for (final cell in value.values(source)) {
      if (cell is CellError) throw _ErrorResult(cell);
      if (cell is num) yield cell;
    }
  }
}

Iterable<Object?> _all(CellSource source, List<_Node> arguments) sync* {
  for (final argument in arguments) {
    final value = argument(source);
    if (value is _Reference) {
      yield* value.values(source);
    } else {
      yield value;
    }
  }
}

/// Calls [use] when the number of arguments is right.
_Function _with(int least, int most, _Function use) =>
    (source, arguments) => arguments.length < least || arguments.length > most
    ? throw UnknownFormulaException()
    : use(source, arguments);

num _round(num number, int digits) {
  if (digits > 15 || digits < -15) throw UnknownFormulaException();
  final factor = pow(10, digits.abs());
  final scaled = digits < 0 ? number / factor : number * factor;
  // Removes the noise of binary fractions, so that 1.005 becomes 1.01.
  final clean = double.parse(scaled.toDouble().toStringAsPrecision(15));
  final rounded = clean.roundToDouble();
  return digits < 0 ? rounded * factor : rounded / factor;
}

final _functions = <String, _Function>{
  'SUM': (source, arguments) =>
      _numbers(source, arguments).fold<num>(0, (a, b) => a + b),
  'PRODUCT': (source, arguments) {
    final numbers = [..._numbers(source, arguments)];
    return numbers.isEmpty ? 0 : numbers.fold<num>(1, (a, b) => a * b);
  },
  'AVERAGE': (source, arguments) {
    final numbers = [..._numbers(source, arguments)];
    if (numbers.isEmpty) throw const _ErrorResult(CellError.divisionByZero);
    return numbers.fold<num>(0, (a, b) => a + b) / numbers.length;
  },
  'MIN': (source, arguments) =>
      _numbers(source, arguments).fold<num?>(null, _smaller) ?? 0,
  'MAX': (source, arguments) =>
      _numbers(source, arguments).fold<num?>(null, _larger) ?? 0,
  'COUNT': (source, arguments) =>
      _all(source, arguments).whereType<num>().length,
  'COUNTA': (source, arguments) =>
      _all(source, arguments).where((value) => value != null).length,
  'ABS': _with(
    1,
    1,
    (source, arguments) => _number(arguments[0](source)).abs(),
  ),
  'INT': _with(
    1,
    1,
    (source, arguments) => _number(arguments[0](source)).floor(),
  ),
  'ROUND': _with(
    2,
    2,
    (source, arguments) => _round(
      _number(arguments[0](source)),
      _number(arguments[1](source)).truncate(),
    ),
  ),
  'IF': _with(2, 3, (source, arguments) {
    if (_flag(arguments[0](source))) return arguments[1](source);
    return arguments.length > 2 ? arguments[2](source) : false;
  }),
  'IFERROR': _with(2, 2, (source, arguments) {
    try {
      final value = arguments[0](source);
      final isError =
          value is CellError || value is _Cell && value.value is CellError;
      return isError ? arguments[1](source) : value;
    } on _ErrorResult {
      return arguments[1](source);
    }
  }),
  'NOT': _with(1, 1, (source, arguments) => !_flag(arguments[0](source))),
  'AND': _with(1, 255, (source, arguments) {
    // No shortcut: an error in any argument counts.
    return [for (final argument in arguments) _flag(argument(source))]
        .every((flag) => flag);
  }),
  'OR': _with(1, 255, (source, arguments) {
    return [for (final argument in arguments) _flag(argument(source))]
        .any((flag) => flag);
  }),
  'CONCATENATE': (source, arguments) =>
      [for (final argument in arguments) _textOf(argument(source))].join(),
};

num _smaller(num? a, num b) => a == null || b < a ? b : a;
num _larger(num? a, num b) => a == null || b > a ? b : a;
