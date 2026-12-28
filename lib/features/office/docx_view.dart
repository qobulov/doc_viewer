import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../l10n/l10n.dart';
import '../../shared/anchored_list.dart';
import '../../shared/pinch_detector.dart';
import 'docx_reader.dart';
import 'pptx_reader.dart' show ShapeNote;
import 'office_editing.dart';
import 'paragraph_view.dart';
import 'shape_outline.dart';
import 'styled_text.dart';

/// The document as one long page that fits the width of the phone. Two fingers
/// make the text larger; the lines still fit the screen.
class DocxView extends StatefulWidget {
  const DocxView({
    super.key,
    required this.blocks,
    this.editing,
    this.search = const OfficeSearch(),
  });

  final List<DocBlock> blocks;
  final OfficeEditing? editing;
  final OfficeSearch search;

  @override
  State<DocxView> createState() => _DocxViewState();
}

Future<List<String>> findInDocx(List<DocBlock> blocks, RegExp pattern) async =>
    [
      for (final block in blocks)
        for (final paragraph in paragraphsIn(block))
          if (pattern.hasMatch(paragraph.text.text)) ?paragraph.text.id,
    ];

class _DocxViewState extends State<DocxView> {
  final _list = GlobalKey<AnchoredListState>();
  double _zoom = 1;
  double _zoomAtStart = 1;
  bool _isPinching = false;

  /// A sheet of paper on a wide screen; the whole screen on a phone.
  static const _sheetWidth = 760.0;
  bool _isPhone = false;

  /// Larger than on paper, to be read without zooming.
  double get _scale => (_isPhone ? 1.4 : 1.6) * _zoom;

  void _startPinch(Offset center) {
    _list.currentState?.anchorAt(center.dy);
    setState(() {
      _isPinching = true;
      _zoomAtStart = _zoom;
    });
  }

  void _pinch(double scale, Offset center) {
    final zoom = (_zoomAtStart * scale).clamp(0.7, 3.0);
    if ((zoom - _zoom).abs() < 0.01) return;
    _list.currentState?.scaleAround(center.dy, zoom / _zoom);
    setState(() => _zoom = zoom);
  }

  bool get _isNight => Theme.of(context).brightness == Brightness.dark;

  int get _start {
    final id = widget.search.current;
    if (id == null) return 0;
    final index = widget.blocks.indexWhere(
      (block) => paragraphsIn(block).any((other) => other.text.id == id),
    );
    return index < 0 ? 0 : index;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      _isPhone = constraints.maxWidth < 600;
      return _page(context, _textWidth(constraints.maxWidth));
    },
  );

  Widget _page(BuildContext context, double textWidth) {
    final colors = Theme.of(context).colorScheme;
    final look = _Look(_scale, _zoom, _isNight, maxWidth: textWidth);
    final list = AnchoredList(
      key: _list,
      itemCount: widget.blocks.length,
      itemBuilder: (_, index) => _block(widget.blocks[index], look),
      start: _start,
      target: widget.search.current,
      padding: _isPhone
          ? const EdgeInsets.fromLTRB(16, 16, 16, 32)
          : const EdgeInsets.fromLTRB(48, 40, 48, 48),
      maxWidth: _sheetWidth * max(1, _zoom),
      physics: _isPinching ? const NeverScrollableScrollPhysics() : null,
    );
    return ColoredBox(
      color: colors.surfaceContainer,
      child: PinchDetector(
        onStart: _startPinch,
        onUpdate: _pinch,
        onEnd: () => setState(() => _isPinching = false),
        child: Stack(
          alignment: Alignment.topCenter,
          children: [
            // The sheet stays, the text moves over it.
            SizedBox(
              width: _sheetWidth * max(1, _zoom),
              height: double.infinity,
              child: ColoredBox(color: colors.surfaceContainerLowest),
            ),
            // Also while editing: taking it away would lose the place.
            SelectionArea(child: list),
          ],
        ),
      ),
    );
  }

  /// The space for text, where the page is [width] wide.
  double _textWidth(double width) =>
      min(width, _sheetWidth) - (_isPhone ? 32 : 96);

  Widget _block(DocBlock block, _Look look) => switch (block) {
    DocParagraph() => _paragraph(block, look),
    DocRow() => _TableRow(
      row: block,
      buildBlock: (block) => _block(block, look),
      isNight: look.isNight,
    ),
    DocBoxes() => _BoxesView(
      block,
      buildBlock: (block) => _block(block, _Look(1, 1, look.isNight)),
      scale: look.scale,
      // Wider than the screen only when it is zoomed.
      maxWidth: look.maxWidth * _zoom,
      isNight: look.isNight,
    ),
  };

  Widget _paragraph(DocParagraph block, _Look look) {
    final text = ParagraphView(
      paragraph: block.text,
      scale: look.scale,
      editing: widget.editing,
      search: widget.search,
      isNight: look.isNight,
    );
    final content = block.images.isEmpty
        ? text
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final image in block.images)
                _DocImageView(image, look.scale),
              if (block.text.text.isNotEmpty) text,
            ],
          );
    final border = block.border;
    return Padding(
      padding: EdgeInsets.only(bottom: block.spaceAfter * look.space),
      child: border == null
          ? content
          : DecoratedBox(
              decoration: BoxDecoration(border: _shown(border, look)),
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 2 * look.scale),
                child: content,
              ),
            ),
    );
  }
}

Border _shown(Border border, _Look look) {
  BorderSide side(BorderSide of) => of == BorderSide.none
      ? of
      : BorderSide(
          color: pageColor(of.color, isNight: look.isNight),
          width: of.width * look.scale,
        );
  return Border(
    top: side(border.top),
    right: side(border.right),
    bottom: side(border.bottom),
    left: side(border.left),
  );
}

/// How large the blocks are drawn.
class _Look {
  const _Look(
    this.scale,
    this.space,
    this.isNight, {
    this.maxWidth = double.infinity,
  });

  /// Pixels for a point of text, and for one between paragraphs.
  final double scale;
  final double space;
  final bool isNight;

  /// For what cannot be broken into lines, without zoom.
  final double maxWidth;
}

/// Text boxes, lines and other shapes as they lie on the page.
class _BoxesView extends StatelessWidget {
  const _BoxesView(
    this.block, {
    required this.buildBlock,
    required this.scale,
    required this.maxWidth,
    required this.isNight,
  });

  final DocBoxes block;

  /// For the text inside, in points.
  final Widget Function(DocBlock) buildBlock;
  final double scale;
  final double maxWidth;
  final bool isNight;

  @override
  Widget build(BuildContext context) {
    final size = block.size;
    if (size.isEmpty) return const SizedBox();
    final width = min(size.width * scale, maxWidth);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 4 * scale),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: width,
          height: width / size.aspectRatio,
          child: FittedBox(
            fit: BoxFit.fill,
            child: SizedBox.fromSize(
              size: size,
              child: Stack(
                clipBehavior: Clip.none,
                children: [for (final box in block.boxes) _box(box)],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _box(DocBox box) {
    final look = box.look;
    Color? shown(Color? color) =>
        color == null ? null : pageColor(color, isNight: isNight);
    final image = box.image;
    final text = box.blocks.isEmpty ? null : _text(box);
    return Positioned.fromRect(
      rect: box.place,
      child: Transform.rotate(
        angle: look.angle,
        child: CustomPaint(
          painter: ShapePainter(
            outline: look.outline,
            fill: shown(look.fill),
            line: shown(look.line),
            lineWidth: look.lineWidth,
          ),
          child: image == null
              ? text
              : ShapeImage(image, outline: look.outline, child: text),
        ),
      ),
    );
  }

  Widget _text(DocBox box) => Padding(
    padding: box.look.padding,
    // Fonts differ from Word's: rather a line too low than a line missing.
    child: OverflowBox(
      alignment: Alignment(-1, box.look.vertical),
      maxHeight: double.infinity,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [for (final block in box.blocks) buildBlock(block)],
      ),
    ),
  );
}

class _DocImageView extends StatelessWidget {
  const _DocImageView(this.image, this.scale);

  final DocImage image;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final size = Size(image.width * scale, image.height * scale);
    // No LayoutBuilder here: a table asks its cells how high they are.
    return Align(
      child: _NoWiderThan(
        size.width,
        child: AspectRatio(
          aspectRatio: size.isEmpty ? 1 : size.aspectRatio,
          child: Image.memory(
            image.bytes,
            // A drawing without a background is made for white paper.
            frameBuilder: (_, picture, _, _) =>
                ColoredBox(color: Colors.white, child: picture),
            // Word stretches a picture to its frame.
            fit: BoxFit.fill,
            // The same for every zoom, so that it does not blink.
            cacheWidth:
                (MediaQuery.sizeOf(context).width *
                        MediaQuery.devicePixelRatioOf(context))
                    .round(),
            errorBuilder: (_, _, _) => PictureNote(size: size),
          ),
        ),
      ),
    );
  }
}

/// A box up to [width] that also tells its height for this width; a
/// [ConstrainedBox] answers for all the width it is asked about.
class _NoWiderThan extends SingleChildRenderObjectWidget {
  const _NoWiderThan(this.width, {required super.child});

  final double width;

  BoxConstraints get _constraints => BoxConstraints(maxWidth: width);

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderNoWiderThan(additionalConstraints: _constraints);

  @override
  void updateRenderObject(BuildContext context, _RenderNoWiderThan box) =>
      box.additionalConstraints = _constraints;
}

class _RenderNoWiderThan extends RenderConstrainedBox {
  _RenderNoWiderThan({required super.additionalConstraints});

  double _narrowed(double width) => min(width, additionalConstraints.maxWidth);

  @override
  double computeMinIntrinsicHeight(double width) =>
      super.computeMinIntrinsicHeight(_narrowed(width));

  @override
  double computeMaxIntrinsicHeight(double width) =>
      super.computeMaxIntrinsicHeight(_narrowed(width));
}

/// Stands for a picture or a chart that the app cannot draw.
class PictureNote extends StatelessWidget {
  const PictureNote({
    super.key,
    required this.size,
    this.note = ShapeNote.picture,
  });

  final Size size;
  final ShapeNote note;

  @override
  Widget build(BuildContext context) => Container(
    width: size.width,
    height: size.height,
    alignment: Alignment.center,
    color: const Color(0x22808080),
    child: Text(switch (note) {
      ShapeNote.picture => context.l10n.picture,
      ShapeNote.chart => context.l10n.chart,
    }, style: const TextStyle(color: Color(0xFF808080))),
  );
}

class _TableRow extends StatelessWidget {
  const _TableRow({
    required this.row,
    required this.buildBlock,
    required this.isNight,
  });

  final DocRow row;
  final Widget Function(DocBlock) buildBlock;
  final bool isNight;

  static const _side = BorderSide(color: Color(0xFFA0A0A0));

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, cell) in row.cells.indexed)
            Expanded(
              flex: max(1, cell.width.round()),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: switch (cell.fill) {
                    final fill? => pageColor(fill, isNight: isNight),
                    null => null,
                  },
                  border: Border(
                    top: row.isFirst ? _side : BorderSide.none,
                    left: index == 0 ? _side : BorderSide.none,
                    right: _side,
                    bottom: _side,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final block in cell.blocks) buildBlock(block),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
