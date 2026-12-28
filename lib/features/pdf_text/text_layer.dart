import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import '../pdf_markup/markup_layer.dart' show PageOnScreen;
import 'pdf_text_session.dart';

/// Lies over the PDF viewer while the user changes the text: a tap selects a
/// line, everything else goes to the viewer.
class TextLayer extends StatelessWidget {
  const TextLayer({
    super.key,
    required this.session,
    required this.controller,
    required this.onTap,
  });

  final PdfTextSession session;
  final PdfViewerController controller;
  final void Function(int page, PdfPoint point) onTap;

  void _tap(TapUpDetails details) {
    final hit = controller.getPdfPageHitTestResult(
      controller.localToDocument(details.localPosition),
      useDocumentLayoutCoordinates: true,
    );
    if (hit != null) onTap(hit.page.pageNumber, hit.offset);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    onTapUp: _tap,
    child: ListenableBuilder(
      listenable: Listenable.merge([session, controller]),
      builder: (context, _) => Stack(children: [?_frame(context)]),
    ),
  );

  Widget? _frame(BuildContext context) {
    final selected = session.selected;
    if (selected == null || !controller.isReady) return null;
    final number = selected.place.page;
    final box = selected.box.toRect(page: controller.pages[number - 1]);
    final color = Theme.of(context).colorScheme.primary;
    return Positioned.fromRect(
      rect: PageOnScreen(controller, number).toScreen(box).inflate(4),
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            border: Border.all(color: color, width: 2),
            borderRadius: BorderRadius.circular(4),
          ),
        ),
      ),
    );
  }
}
