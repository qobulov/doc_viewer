import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../shared/anchored_list.dart';
import '../../shared/app_icons.dart';
import 'markdown_reader.dart';

/// A Markdown file as a page with headings, lists and tables.
class MarkdownView extends StatelessWidget {
  const MarkdownView({
    super.key,
    required this.blocks,
    required this.start,
    required this.onLink,
    this.highlight,
  });

  final List<MdBlock> blocks;

  /// The block at the top, when it changes.
  final int start;
  final ValueChanged<String> onLink;
  final RegExp? highlight;

  @override
  Widget build(BuildContext context) => SelectionArea(
    child: AnchoredList(
      itemCount: blocks.length,
      itemBuilder: (_, index) =>
          _Block(block: blocks[index], highlight: highlight, onLink: onLink),
      start: start,
      target: start,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      maxWidth: 760,
    ),
  );
}

class _Block extends StatelessWidget {
  const _Block({
    required this.block,
    required this.highlight,
    required this.onLink,
  });

  final MdBlock block;
  final RegExp? highlight;
  final ValueChanged<String> onLink;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final Widget content = switch (block) {
      final MdText text => _text(context, text),
      final MdCode code => _code(context, code),
      final MdTable table => _table(context, table),
      MdRule() => const Divider(height: 32),
    };
    Widget result = Padding(
      padding: EdgeInsets.only(left: block.indent * 24.0),
      child: content,
    );
    for (var depth = 0; depth < block.quote; depth++) {
      result = DecoratedBox(
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: colors.outline, width: 3)),
        ),
        child: Padding(padding: const EdgeInsets.only(left: 14), child: result),
      );
    }
    return result;
  }

  static TextStyle _style(BuildContext context, MdText text) {
    final colors = Theme.of(context).colorScheme;
    final body = TextStyle(
      fontSize: 16,
      height: 1.55,
      color: text.quote > 0 ? colors.onSurfaceVariant : colors.onSurface,
    );
    if (text.level == 0) return body;
    final size = const [28.0, 23.0, 20.0, 18.0, 16.0, 16.0][text.level - 1];
    return body.copyWith(
      fontSize: size,
      height: 1.3,
      fontWeight: FontWeight.w700,
    );
  }

  Widget _text(BuildContext context, MdText text) {
    final style = _style(context, text);
    final isHeading = text.level > 0;
    final body = _RunsText(
      runs: text.runs,
      style: style,
      highlight: highlight,
      onLink: onLink,
    );
    return Padding(
      padding: EdgeInsets.only(
        top: isHeading ? 20 : 4,
        bottom: text.indent > 0 ? 4 : 8,
      ),
      child: Semantics(
        header: isHeading,
        child: text.mark == MdMark.none
            ? body
            : Stack(
                clipBehavior: Clip.none,
                children: [
                  body,
                  Positioned(left: -28, child: _mark(context, text, style)),
                ],
              ),
      ),
    );
  }

  Widget _mark(BuildContext context, MdText text, TextStyle style) {
    final colors = Theme.of(context).colorScheme;
    final lineHeight = MediaQuery.textScalerOf(context)
        .scale(style.fontSize! * style.height!);
    final sign = switch (text.mark) {
      MdMark.checked || MdMark.unchecked => Icon(
        text.mark == MdMark.checked
            ? AppIcons.checkBox
            : AppIcons.checkBoxOutlineBlank,
        size: 20,
        color: colors.primary,
        semanticLabel: text.mark == MdMark.checked
            ? context.l10n.done
            : context.l10n.notDone,
      ),
      MdMark.number => Text(
        text.number,
        style: style.copyWith(color: colors.primary),
        softWrap: false,
      ),
      _ => Text('•', style: style.copyWith(color: colors.primary)),
    };
    return SizedBox(
      width: 24,
      height: lineHeight,
      child: OverflowBox(
        maxWidth: 48,
        alignment: Alignment.centerRight,
        child: sign,
      ),
    );
  }

  Widget _code(BuildContext context, MdCode code) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(10),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.all(14),
        child: _RunsText(
          runs: [MdRun(code.text)],
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 14,
            height: 1.45,
            color: colors.onSurface,
          ),
          highlight: highlight,
          onLink: onLink,
        ),
      ),
    );
  }

  /// A wide table scrolls sideways.
  Widget _table(BuildContext context, MdTable table) {
    final colors = Theme.of(context).colorScheme;
    final style = TextStyle(fontSize: 15, height: 1.4, color: colors.onSurface);
    final columns = table.rows.firstOrNull?.length ?? 0;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Table(
        defaultColumnWidth: const _CellWidth(),
        border: TableBorder.all(color: colors.outlineVariant),
        children: [
          for (final (index, row) in table.rows.indexed)
            TableRow(
              decoration: BoxDecoration(
                color: index == 0 ? colors.surfaceContainerHigh : null,
              ),
              children: [
                for (var column = 0; column < columns; column++)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    child: _RunsText(
                      runs: row.elementAtOrNull(column) ?? const [],
                      style: index == 0
                          ? style.copyWith(fontWeight: FontWeight.w700)
                          : style,
                      align: switch (table.aligns[column]) {
                        MdAlign.start => TextAlign.start,
                        MdAlign.center => TextAlign.center,
                        MdAlign.end => TextAlign.end,
                      },
                      highlight: highlight,
                      onLink: onLink,
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// As wide as the text, but a long one breaks into lines.
class _CellWidth extends IntrinsicColumnWidth {
  const _CellWidth();

  static const _most = 260.0;

  @override
  double maxIntrinsicWidth(Iterable<RenderBox> cells, double containerWidth) =>
      super.maxIntrinsicWidth(cells, containerWidth).clamp(0, _most);
}

class _RunsText extends StatefulWidget {
  const _RunsText({
    required this.runs,
    required this.style,
    required this.highlight,
    required this.onLink,
    this.align,
  });

  final List<MdRun> runs;
  final TextStyle style;
  final TextAlign? align;
  final RegExp? highlight;
  final ValueChanged<String> onLink;

  @override
  State<_RunsText> createState() => _RunsTextState();
}

class _RunsTextState extends State<_RunsText> {
  final _taps = <TapGestureRecognizer>[];

  @override
  void dispose() {
    _clearTaps();
    super.dispose();
  }

  void _clearTaps() {
    for (final tap in _taps) {
      tap.dispose();
    }
    _taps.clear();
  }

  @override
  Widget build(BuildContext context) {
    _clearTaps();
    final text = [for (final run in widget.runs) run.text].join();
    final matches = [...?widget.highlight?.allMatches(text)];
    final spans = <TextSpan>[];
    var start = 0;
    for (final run in widget.runs) {
      spans.addAll(_spans(context, run, start, matches));
      start += run.text.length;
    }
    return Text.rich(
      TextSpan(children: spans),
      style: widget.style,
      textAlign: widget.align,
    );
  }

  Iterable<TextSpan> _spans(
    BuildContext context,
    MdRun run,
    int start,
    List<Match> matches,
  ) sync* {
    final colors = Theme.of(context).colorScheme;
    final link = run.link;
    TapGestureRecognizer? tap;
    if (link != null) {
      tap = TapGestureRecognizer()..onTap = () => widget.onLink(link);
      _taps.add(tap);
    }
    final style = TextStyle(
      fontWeight: run.isBold ? FontWeight.w700 : null,
      fontStyle: run.isItalic ? FontStyle.italic : null,
      fontFamily: run.isCode ? 'monospace' : null,
      backgroundColor: run.isCode ? colors.surfaceContainerHigh : null,
      color: link == null ? null : colors.primary,
      decoration: TextDecoration.combine([
        if (run.isStruck) TextDecoration.lineThrough,
        if (link != null) TextDecoration.underline,
      ]),
    );
    final end = start + run.text.length;
    var from = start;
    TextSpan part(int to, TextStyle style) => TextSpan(
      text: run.text.substring(from - start, to - start),
      style: style,
      recognizer: tap,
    );
    for (final match in matches) {
      if (match.end <= from || match.start >= end) continue;
      if (match.start > from) {
        yield part(match.start, style);
        from = match.start;
      }
      final to = match.end < end ? match.end : end;
      yield part(
        to,
        style.copyWith(
          color: colors.onTertiaryContainer,
          backgroundColor: colors.tertiaryContainer,
        ),
      );
      from = to;
    }
    if (from < end) yield part(end, style);
  }
}
