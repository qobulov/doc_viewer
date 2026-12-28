import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:two_dimensional_scrollables/two_dimensional_scrollables.dart';

import '../../../l10n/l10n.dart';
import '../../../shared/pinch_detector.dart';
import '../office_editing.dart';
import '../styled_text.dart' show matchColor;
import 'calculator.dart';
import 'cell_edits.dart';
import 'cell_format.dart';
import 'cell_reference.dart';
import 'workbook.dart';

/// The sheets of a workbook; the names of rows and columns stay in place.
class XlsxView extends StatefulWidget {
  const XlsxView({
    super.key,
    required this.workbook,
    this.editing,
    this.search = const OfficeSearch(),
  });

  final Workbook workbook;
  final OfficeEditing? editing;
  final OfficeSearch search;

  @override
  State<XlsxView> createState() => _XlsxViewState();
}

String _shownText(Workbook workbook, Cell? cell, Object? value) =>
    workbook.styleOf(cell).format.show(value, from1904: workbook.startsIn1904);

/// A number is found as it is shown, "12 000", and as it is typed, "12000".
bool _matches(RegExp pattern, String shown, Object? value) =>
    pattern.hasMatch(shown.replaceAll('\u00A0', ' ')) ||
    (value is num && pattern.hasMatch(plainNumber(value)));

Future<List<String>> findInXlsx(Workbook workbook, RegExp pattern) async {
  final found = <String>[];
  var count = 0;
  for (final (index, sheet) in workbook.sheets.indexed) {
    if (sheet.isHidden) continue;
    for (final MapEntry(:key, value: cell) in sheet.cells.entries) {
      final (:row, :column) = Sheet.placeOf(key);
      // There is nothing to go to after what the table shows.
      if (row >= Sheet.maxShownRows || column >= Sheet.maxShownColumns) {
        continue;
      }
      // Lets the screen move while a large sheet is searched.
      if (++count % 4000 == 0) await Future<void>.delayed(Duration.zero);
      final shown = _shownText(workbook, cell, cell.value);
      if (!_matches(pattern, shown, cell.value)) continue;
      found.add(cellId((sheet: index, row: row, column: column)));
    }
  }
  return found;
}

class _XlsxViewState extends State<XlsxView> {
  List<int> get _visible => [
    for (final (index, sheet) in widget.workbook.sheets.indexed)
      if (!sheet.isHidden) index,
  ];
  late int _sheet = _visible.firstOrNull ?? 0;
  Map<String, String> _texts = const {};
  late var _calculator = Calculator(widget.workbook, const {});

  /// The cell whose whole content is shown while reading.
  CellPlace? _shown;
  double _zoom = 1;

  @override
  void didUpdateWidget(XlsxView old) {
    super.didUpdateWidget(old);
    final found = widget.search.current;
    if (found != null && found != old.search.current) {
      _shown = placeOf(found);
      _sheet = _shown!.sheet;
    }
    final texts = widget.editing?.edits.texts ?? const <String, String>{};
    if (widget.workbook == old.workbook && mapEquals(texts, _texts)) return;
    _texts = {...texts};
    _calculator = Calculator(
      widget.workbook,
      inputsOf(widget.workbook, _texts),
    );
  }

  void _tap(CellPlace place) {
    final editing = widget.editing;
    if (editing == null) {
      setState(() => _shown = place);
      return;
    }
    final cell = widget.workbook.cell(place);
    if (cell?.isLocked ?? false) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.l10n.arrayFormula)));
      return;
    }
    editing.onTap(_piece(place));
  }

  EditPiece _piece(CellPlace place) => EditPiece(
    id: cellId(place),
    text: editText(widget.workbook, widget.workbook.cell(place)),
    label: cellName(place.row, place.column),
    keyboard: _keyboardFor(place),
    right: () => _piece(_next(place, columns: 1)),
    below: () => _piece(_next(place, rows: 1)),
  );

  /// The next cell that can be changed, in the same row or column.
  CellPlace _next(CellPlace place, {int rows = 0, int columns = 0}) {
    final sheet = widget.workbook.sheets[place.sheet];
    var (:row, :column, sheet: _) = place;
    while (true) {
      final area = sheet.mergeAt(row, column);
      if (rows > 0) row = (area?.bottom ?? row) + 1;
      if (columns > 0) column = (area?.right ?? column) + 1;
      if (row >= Sheet.maxShownRows || column >= Sheet.maxShownColumns) {
        return place;
      }
      final next = (sheet: place.sheet, row: row, column: column);
      final target = sheet.mergeAt(row, column);
      // Covered by a merged area that belongs to another row or column.
      final isCovered =
          target != null && (target.top != row || target.left != column);
      final isLocked = widget.workbook.cell(next)?.isLocked ?? false;
      if (!isCovered && !isLocked) return next;
    }
  }

  /// An empty cell is probably filled like the one above it.
  TextInputType _keyboardFor(CellPlace place) {
    for (var row = place.row; row >= max(0, place.row - 1); row--) {
      final other = (sheet: place.sheet, row: row, column: place.column);
      if (_calculator.formulaAt(other) != null) return TextInputType.text;
      final value = _calculator.resultAt(other);
      if (value == null) continue;
      if (value is! num) return TextInputType.text;
      final format = widget.workbook
          .styleOf(widget.workbook.cellOrNew(other))
          .format;
      return format.kind == FormatKind.date ||
              format.kind == FormatKind.duration
          ? TextInputType.datetime
          : const TextInputType.numberWithOptions(signed: true, decimal: true);
    }
    return TextInputType.text;
  }

  @override
  Widget build(BuildContext context) {
    if (_visible.isEmpty) return const SizedBox.shrink();
    final shown = widget.editing == null ? _shown : null;
    final selected = widget.editing?.selected;
    return Column(
      children: [
        Expanded(
          child: _SheetTable(
            // Each sheet starts at its first cell.
            key: ValueKey(_sheet),
            index: _sheet,
            calculator: _calculator,
            isEditing: widget.editing != null,
            selected: selected == null ? shown : placeOf(selected),
            pattern: widget.search.pattern,
            zoom: _zoom,
            onZoom: (zoom) => setState(() => _zoom = zoom),
            onTap: _tap,
          ),
        ),
        if (shown != null) _content(shown),
        if (_visible.length > 1) _sheetNames(),
      ],
    );
  }

  Widget _content(CellPlace place) {
    final cell = widget.workbook.cell(place);
    final value = _shownText(widget.workbook, cell, cell?.value);
    final formula = cell?.formula;
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxHeight: 160),
      color: Theme.of(context).colorScheme.surfaceContainer,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: SingleChildScrollView(
        child: SelectableText(
          [
            '${cellName(place.row, place.column)}:  $value',
            if (formula != null) '=$formula',
          ].join('\n'),
        ),
      ),
    );
  }

  Widget _sheetNames() => Container(
    width: double.infinity,
    color: Theme.of(context).colorScheme.surfaceContainerLow,
    child: SafeArea(
      top: false,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Row(
          spacing: 8,
          children: [
            for (final index in _visible)
              ChoiceChip(
                label: Text(widget.workbook.sheets[index].name),
                selected: index == _sheet,
                onSelected: (_) => setState(() {
                  _sheet = index;
                  _shown = null;
                }),
              ),
          ],
        ),
      ),
    ),
  );
}

class _SheetTable extends StatefulWidget {
  const _SheetTable({
    super.key,
    required this.index,
    required this.calculator,
    required this.isEditing,
    required this.selected,
    required this.pattern,
    required this.zoom,
    required this.onZoom,
    required this.onTap,
  });

  final int index;
  final Calculator calculator;
  final bool isEditing;
  final CellPlace? selected;

  /// Cells with this text are marked.
  final RegExp? pattern;
  final double zoom;
  final ValueChanged<double> onZoom;
  final ValueChanged<CellPlace> onTap;

  @override
  State<_SheetTable> createState() => _SheetTableState();
}

class _SheetTableState extends State<_SheetTable> with WidgetsBindingObserver {
  static const _fontSize = 14.0;

  /// Empty places after the last cell, to write more.
  static const _moreRows = 30;
  static const _moreColumns = 5;

  final _vertical = ScrollController();
  final _horizontal = ScrollController();
  bool _isPinching = false;
  double _zoomAtStart = 1;

  /// How many of the frozen rows and columns fit on the screen.
  int _frozenRows = 0;
  int _frozenColumns = 0;

  Sheet get _sheet => widget.calculator.workbook.sheets[widget.index];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _showSelected();
  }

  @override
  void didUpdateWidget(_SheetTable old) {
    super.didUpdateWidget(old);
    if (widget.selected != old.selected) _showSelected();
  }

  /// The keyboard has opened or the phone was turned.
  @override
  void didChangeMetrics() => _showSelected();

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _vertical.dispose();
    _horizontal.dispose();
    super.dispose();
  }

  // --- Size ---

  double _scaled(double size) =>
      MediaQuery.textScalerOf(context).scale(size) * widget.zoom;

  double get _rowHeight => _scaled(_fontSize) + 20 * widget.zoom;

  /// The first column holds the numbers of the rows.
  double _width(int column) {
    if (column == 0) return _scaled(44);
    final characters = _sheet.columnWidths[column - 1];
    if (characters == 0) return 0;
    return _scaled(((characters ?? 9) * 8 + 12).clamp(40, 320).toDouble());
  }

  ({int rows, int columns}) get _size {
    final used = widget.calculator.sizeOf(widget.index);
    final more = widget.isEditing ? 1 : 0;
    final selected = widget.selected;
    final rows = max(
      max(used.rows, 1) + more * _moreRows,
      (selected?.row ?? 0) + 1,
    );
    final columns = max(
      max(used.columns, 1) + more * _moreColumns,
      (selected?.column ?? 0) + 1,
    );
    return (
      rows: min(rows, Sheet.maxShownRows),
      columns: min(columns, Sheet.maxShownColumns),
    );
  }

  /// How many of the [asked] first rows or columns can stay in place: they
  /// take no more than [room], so that the rest can be scrolled, and no merged
  /// area is cut in two, which the table cannot draw.
  static int _fitting(
    int asked,
    double room,
    double Function(int) extent,
    Iterable<(int, int)> merged,
  ) {
    var count = 0;
    var used = 0.0;
    while (count < asked && (used += extent(count)) <= room) {
      count++;
    }
    for (var i = -1; i != count;) {
      i = count;
      for (final (first, last) in merged) {
        if (first < count && last >= count) count = first;
      }
    }
    return count;
  }

  void _freeze(BoxConstraints screen) {
    final size = _size;
    _frozenRows = _fitting(
      min(_sheet.frozenRows, size.rows),
      screen.maxHeight / 2,
      (_) => _rowHeight,
      _sheet.merged.map((range) => (range.top, range.bottom)),
    );
    _frozenColumns = _fitting(
      min(_sheet.frozenColumns, size.columns),
      screen.maxWidth / 2,
      (column) => _width(column + 1),
      _sheet.merged.map((range) => (range.left, range.right)),
    );
  }

  // --- Moving ---

  void _showSelected() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final place = widget.selected;
      if (!mounted || place == null) return;
      double widths(int from, int to) {
        var sum = 0.0;
        for (var column = from; column < to; column++) {
          sum += _width(column + 1);
        }
        return sum;
      }

      // What is frozen is on the screen already.
      if (place.row >= _frozenRows) {
        _reveal(
          _vertical,
          (place.row - _frozenRows) * _rowHeight,
          _rowHeight,
          (_frozenRows + 1) * _rowHeight,
        );
      }
      if (place.column >= _frozenColumns) {
        _reveal(
          _horizontal,
          widths(_frozenColumns, place.column),
          _width(place.column + 1),
          _width(0) + widths(0, _frozenColumns),
        );
      }
    });
  }

  /// Scrolls only as far as needed. The header covers the start of the view.
  static void _reveal(
    ScrollController controller,
    double start,
    double length,
    double header,
  ) {
    if (!controller.hasClients) return;
    final position = controller.position;
    final least = start + length - (position.viewportDimension - header);
    final target = position.pixels > start
        ? start
        : max(position.pixels, min(least, start));
    if (target == position.pixels) return;
    position.jumpTo(target.clamp(0, position.maxScrollExtent));
  }

  void _pinch(double scale, Offset center) {
    final zoom = (_zoomAtStart * scale).clamp(0.5, 2.5);
    if ((zoom - widget.zoom).abs() < 0.01) return;
    final ratio = zoom / widget.zoom;
    for (final (controller, focus) in [
      (_vertical, center.dy),
      (_horizontal, center.dx),
    ]) {
      final position = controller.position;
      // The point between the fingers keeps its place.
      position.correctPixels(max(0, (position.pixels + focus) * ratio - focus));
    }
    widget.onZoom(zoom);
  }

  // --- Cells ---

  @override
  Widget build(BuildContext context) {
    final line = BorderSide(
      color: Theme.of(context).colorScheme.outlineVariant,
      width: 0.5,
    );
    final decoration = TableSpanDecoration(
      border: TableSpanBorder(trailing: line),
    );
    final size = _size;
    final physics = _isPinching ? const NeverScrollableScrollPhysics() : null;
    return PinchDetector(
      onStart: (_) => setState(() {
        _isPinching = true;
        _zoomAtStart = widget.zoom;
      }),
      onUpdate: _pinch,
      onEnd: () => setState(() => _isPinching = false),
      child: LayoutBuilder(
        builder: (_, screen) {
          _freeze(screen);
          return TableView.builder(
            verticalDetails: ScrollableDetails.vertical(
              controller: _vertical,
              physics: physics,
            ),
            horizontalDetails: ScrollableDetails.horizontal(
              controller: _horizontal,
              physics: physics,
            ),
            pinnedRowCount: 1 + _frozenRows,
            pinnedColumnCount: 1 + _frozenColumns,
            rowCount: size.rows + 1,
            columnCount: size.columns + 1,
            rowBuilder: (_) => TableSpan(
              extent: FixedTableSpanExtent(_rowHeight),
              backgroundDecoration: decoration,
            ),
            columnBuilder: (column) => TableSpan(
              extent: FixedTableSpanExtent(_width(column)),
              backgroundDecoration: decoration,
            ),
            cellBuilder: (_, vicinity) =>
                _cell(vicinity.row - 1, vicinity.column - 1),
          );
        },
      ),
    );
  }

  TableViewCell _cell(int row, int column) {
    if (row < 0 || column < 0) {
      final name = row >= 0
          ? '${row + 1}'
          : column >= 0
          ? columnName(column)
          : '';
      return TableViewCell(child: _Header(name, _scaled(12)));
    }
    final merge = _mergeAt(row, column);
    final place = (
      sheet: widget.index,
      row: merge?.top ?? row,
      column: merge?.left ?? column,
    );
    return TableViewCell(
      rowMergeStart: merge == null ? null : merge.top + 1,
      rowMergeSpan: merge == null ? null : merge.bottom - merge.top + 1,
      columnMergeStart: merge == null ? null : merge.left + 1,
      columnMergeSpan: merge == null ? null : merge.right - merge.left + 1,
      child: _CellView(
        place: place,
        calculator: widget.calculator,
        fontSize: _scaled(_fontSize),
        pattern: widget.pattern,
        isSelected: place == widget.selected,
        onTap: () => widget.onTap(place),
      ),
    );
  }

  /// The merged area around a cell, cut off where the table ends.
  CellRange? _mergeAt(int row, int column) {
    final range = _sheet.mergeAt(row, column);
    if (range == null) return null;
    final size = _size;
    return (
      top: range.top,
      left: range.left,
      bottom: min(range.bottom, size.rows - 1),
      right: min(range.right, size.columns - 1),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text, this.fontSize);

  final String text;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ColoredBox(
      color: colors.surfaceContainerHigh,
      child: Center(
        child: Text(
          text,
          maxLines: 1,
          textScaler: TextScaler.noScaling,
          style: TextStyle(fontSize: fontSize, color: colors.onSurfaceVariant),
        ),
      ),
    );
  }
}

class _CellView extends StatelessWidget {
  const _CellView({
    required this.place,
    required this.calculator,
    required this.fontSize,
    required this.pattern,
    required this.isSelected,
    required this.onTap,
  });

  final CellPlace place;
  final Calculator calculator;
  final double fontSize;
  final RegExp? pattern;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final workbook = calculator.workbook;
    final style = workbook.styleOf(workbook.cellOrNew(place));
    final value = calculator.resultAt(place);
    final isChanged = calculator.inputs.containsKey(place);
    final text = _text(workbook, value);
    final isFound = pattern != null && _matches(pattern!, text, value);
    final fill = isFound
        ? matchColor
        : isChanged
        ? colors.tertiaryContainer
        : style.fill;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: fontSize * 0.4),
        alignment: switch (style.align ?? _naturalAlign(value)) {
          TextAlign.center => Alignment.center,
          TextAlign.right => Alignment.centerRight,
          _ => Alignment.centerLeft,
        },
        decoration: BoxDecoration(
          color: fill,
          border: isSelected
              ? Border.all(color: colors.primary, width: 2)
              : null,
        ),
        child: _fit(
          text,
          isText: value is String && !style.isNumber,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: style.isBold ? FontWeight.bold : null,
            fontStyle: style.isItalic ? FontStyle.italic : null,
            color: isFound
                ? Colors.black
                : isChanged
                ? colors.onTertiaryContainer
                : _readable(style.color, fill, colors),
          ),
        ),
      ),
    );
  }

  /// A number that is cut off would look like another number.
  Widget _fit(String text, {required bool isText, required TextStyle style}) {
    final line = Text(
      text,
      maxLines: 1,
      overflow: isText ? TextOverflow.ellipsis : null,
      textScaler: TextScaler.noScaling,
      style: style,
    );
    return isText ? line : FittedBox(fit: BoxFit.scaleDown, child: line);
  }

  String _text(Workbook workbook, Object? value) => _shownText(
    workbook,
    workbook.cellOrNew(place),
    value,
  ).replaceAll('\n', ' ');

  static TextAlign _naturalAlign(Object? value) => switch (value) {
    num() => TextAlign.right,
    bool() || CellError() || NotCalculated() => TextAlign.center,
    _ => TextAlign.left,
  };

  /// The color of the file, unless it cannot be read on this background, such
  /// as black on the dark theme.
  static Color _readable(Color? color, Color? fill, ColorScheme colors) {
    final background = (fill ?? colors.surface).computeLuminance();
    if (color != null) {
      final text = color.computeLuminance();
      final contrast =
          (max(text, background) + 0.05) / (min(text, background) + 0.05);
      if (contrast >= 2.5) return color;
    }
    if (fill == null) return colors.onSurface;
    return background > 0.35 ? Colors.black : Colors.white;
  }
}
