import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../shared/anchored_list.dart';
import 'docx_view.dart';
import 'office_editing.dart';
import 'paragraph_view.dart';
import 'pptx_reader.dart';
import 'styled_text.dart';

/// All slides below each other, each as wide as the screen. Two fingers make a
/// slide larger; the list stands still until it has its size again.
class PptxView extends StatefulWidget {
  const PptxView({
    super.key,
    required this.slides,
    this.editing,
    this.search = const OfficeSearch(),
  });

  final List<Slide> slides;
  final OfficeEditing? editing;
  final OfficeSearch search;

  @override
  State<PptxView> createState() => _PptxViewState();
}

Iterable<StyledParagraph> _paragraphsOn(Slide slide) => [
  for (final shape in slide.shapes) ...[
    ...shape.text.paragraphs,
    for (final row in shape.rows)
      for (final cell in row.cells) ...cell.text.paragraphs,
  ],
];

Future<List<String>> findInPptx(List<Slide> slides, RegExp pattern) async => [
  for (final slide in slides)
    for (final paragraph in _paragraphsOn(slide))
      if (pattern.hasMatch(paragraph.text)) ?paragraph.id,
];

class _PptxViewState extends State<PptxView> {
  bool _isZoomed = false;

  @override
  Widget build(BuildContext context) {
    final slides = widget.slides;
    final id = widget.search.current;
    final found = id == null
        ? -1
        : slides.indexWhere(
            (slide) => _paragraphsOn(slide).any((other) => other.id == id),
          );
    return AnchoredList(
      physics: _isZoomed ? const NeverScrollableScrollPhysics() : null,
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
      itemCount: slides.length,
      start: found < 0 ? 0 : found,
      target: id,
      itemBuilder: (context, index) => Semantics(
        label: context.l10n.slideOf(index + 1, slides.length),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: _ZoomArea(
            onZoomed: (isZoomed) => setState(() => _isZoomed = isZoomed),
            child: _SlideView(
              slide: slides[index],
              editing: widget.editing,
              search: widget.search,
            ),
          ),
        ),
      ),
    );
  }
}

/// One slide without touch, for a preview.
Widget slidePicture(Slide slide) =>
    _SlideView(slide: slide, editing: null, search: const OfficeSearch());

class _ZoomArea extends StatefulWidget {
  const _ZoomArea({required this.onZoomed, required this.child});

  final ValueChanged<bool> onZoomed;
  final Widget child;

  @override
  State<_ZoomArea> createState() => _ZoomAreaState();
}

class _ZoomAreaState extends State<_ZoomArea> {
  final _controller = TransformationController();
  bool _isZoomed = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _update() {
    final isZoomed = _controller.value.getMaxScaleOnAxis() > 1.01;
    if (isZoomed == _isZoomed) return;
    setState(() => _isZoomed = isZoomed);
    widget.onZoomed(isZoomed);
  }

  @override
  Widget build(BuildContext context) => InteractiveViewer(
    transformationController: _controller,
    maxScale: 5,
    minScale: 1,
    panEnabled: _isZoomed,
    onInteractionEnd: (_) => _update(),
    child: widget.child,
  );
}

class _SlideView extends StatelessWidget {
  const _SlideView({
    required this.slide,
    required this.editing,
    required this.search,
  });

  final Slide slide;
  final OfficeEditing? editing;
  final OfficeSearch search;

  @override
  Widget build(BuildContext context) {
    final image = slide.backgroundImage;
    return AspectRatio(
      aspectRatio: slide.size.aspectRatio,
      child: FittedBox(
        child: SizedBox.fromSize(
          size: slide.size,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: slide.background,
              image: image == null
                  ? null
                  : DecorationImage(
                      image: MemoryImage(image),
                      fit: BoxFit.cover,
                      onError: (_, _) {},
                    ),
            ),
            child: Stack(
              clipBehavior: Clip.hardEdge,
              children: [for (final shape in slide.shapes) _place(shape)],
            ),
          ),
        ),
      ),
    );
  }

  Widget _place(SlideShape shape) => Positioned.fromRect(
    rect: shape.box,
    child: Transform.rotate(
      angle: shape.angle,
      child: _ShapeView(shape: shape, editing: editing, search: search),
    ),
  );
}

class _ShapeView extends StatelessWidget {
  const _ShapeView({
    required this.shape,
    required this.editing,
    required this.search,
  });

  final SlideShape shape;
  final OfficeEditing? editing;
  final OfficeSearch search;

  @override
  Widget build(BuildContext context) {
    final note = shape.note;
    if (note != null) return PictureNote(size: shape.box.size, note: note);
    if (shape.rows.isNotEmpty) return _table();
    if (shape.outline == 'line') return _line();
    return DecoratedBox(
      decoration: _decoration(),
      child: shape.text.paragraphs.isEmpty
          ? null
          : _SlideTextView(text: shape.text, editing: editing, search: search),
    );
  }

  Widget _line() => ColoredBox(
    color: shape.line ?? Colors.transparent,
    child: SizedBox(
      width: shape.box.width < 1 ? shape.lineWidth : null,
      height: shape.box.height < 1 ? shape.lineWidth : null,
    ),
  );

  Decoration _decoration() {
    final line = shape.line;
    final side = line == null
        ? BorderSide.none
        : BorderSide(color: line, width: shape.lineWidth);
    final image = shape.image;
    return ShapeDecoration(
      color: shape.fill,
      image: image == null
          ? null
          : DecorationImage(
              image: MemoryImage(image),
              fit: BoxFit.fill,
              onError: (_, _) {},
            ),
      shape: switch (shape.outline) {
        'ellipse' => OvalBorder(side: side),
        'roundRect' => RoundedRectangleBorder(
          side: side,
          borderRadius: BorderRadius.circular(shape.box.shortestSide * 0.16667),
        ),
        _ => RoundedRectangleBorder(side: side),
      },
    );
  }

  Widget _table() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [for (final row in shape.rows) _tableRow(row)],
    );
  }

  Widget _tableRow(SlideRow row) {
    final cells = <Widget>[];
    var column = 0;
    for (final cell in row.cells) {
      final width = shape.columnWidths
          .skip(column)
          .take(cell.span)
          .fold(0.0, (a, b) => a + b);
      column += cell.span;
      cells.add(
        Expanded(
          flex: width < 1 ? 1 : width.round(),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: cell.fill,
              border: Border.all(color: Colors.black26, width: 0.5),
            ),
            child: _SlideTextView(
              text: cell.text,
              editing: editing,
              search: search,
              isInBox: false,
            ),
          ),
        ),
      );
    }
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: row.height),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: cells,
        ),
      ),
    );
  }
}

class _SlideTextView extends StatelessWidget {
  const _SlideTextView({
    required this.text,
    required this.editing,
    required this.search,
    this.isInBox = true,
  });

  final SlideText text;
  final OfficeEditing? editing;
  final OfficeSearch search;

  /// The height is given by a shape, not by the text as in a table.
  final bool isInBox;

  @override
  Widget build(BuildContext context) {
    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final paragraph in text.paragraphs)
          ParagraphView(
            paragraph: paragraph,
            scale: text.scale,
            editing: editing,
            search: search,
          ),
      ],
    );
    return Padding(
      padding: text.padding,
      child: !isInBox
          ? column
          // Text that is higher than its box goes over the edge.
          : OverflowBox(
              minHeight: 0,
              maxHeight: double.infinity,
              alignment: Alignment(0, text.vertical),
              child: column,
            ),
    );
  }
}
