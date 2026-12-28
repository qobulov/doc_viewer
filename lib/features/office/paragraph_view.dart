import 'package:flutter/material.dart';

import '../../shared/keep_in_view.dart';
import 'office_editing.dart';
import 'styled_text.dart';

class ParagraphView extends StatelessWidget {
  const ParagraphView({
    super.key,
    required this.paragraph,
    required this.scale,
    this.editing,
    this.search = const OfficeSearch(),
    this.isNight = false,
  });

  final StyledParagraph paragraph;

  /// Pixels for a point.
  final double scale;
  final OfficeEditing? editing;
  final OfficeSearch search;

  /// The page is dark. Slides keep their own colors in both themes.
  final bool isNight;

  Color get _selected =>
      isNight ? const Color(0xFF8FC9CC) : const Color(0xFF2F6F73);

  static const _changed = Color(0x2E38894A);
  static const _empty = Color(0x14808080);

  bool get _isFound =>
      search.pattern != null &&
      search.current == paragraph.id &&
      paragraph.id != null;

  bool get _isSelected =>
      paragraph.id != null && editing?.selected == paragraph.id;

  @override
  Widget build(BuildContext context) => KeepInView(
    isActive: _isFound || _isSelected,
    child: _touchable(_content()),
  );

  Widget _content() {
    final text = editing?.edits[paragraph.id ?? ''] ?? paragraph.text;
    final style = paragraph.firstLook.style(scale, isNight: isNight);
    return Padding(
      padding: EdgeInsets.only(left: paragraph.indent * scale),
      child: _withMarker(
        style,
        Text.rich(
          paragraph.spans(
            text,
            scale,
            pattern: search.pattern,
            isCurrent: _isFound,
            isNight: isNight,
          ),
          textAlign: paragraph.align,
          // An empty paragraph is as high as a line of its text.
          strutStyle: StrutStyle.fromTextStyle(style),
          textScaler: TextScaler.noScaling,
        ),
      ),
    );
  }

  Widget _touchable(Widget content) {
    final editing = this.editing;
    if (editing == null || paragraph.id == null) return content;
    final isChanged = editing.edits[paragraph.id!] != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () =>
          editing.onTap(EditPiece(id: paragraph.id!, text: paragraph.text)),
      child: Container(
        // Only what the user needs to see: no frame around every text.
        color: isChanged
            ? _changed
            : paragraph.text.isEmpty
            ? _empty
            : null,
        // In front, so that the text does not move.
        foregroundDecoration: !_isSelected
            ? null
            : BoxDecoration(
                color: _selected.withValues(alpha: 0.08),
                border: Border.all(color: _selected, width: 1.5),
                borderRadius: BorderRadius.circular(4),
              ),
        child: content,
      ),
    );
  }

  Widget _withMarker(TextStyle style, Widget text) {
    if (paragraph.marker.isEmpty) return text;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${paragraph.marker} ',
          style: style,
          textScaler: TextScaler.noScaling,
        ),
        Expanded(child: text),
      ],
    );
  }
}
