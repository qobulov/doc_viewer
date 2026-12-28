import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../l10n/l10n.dart';
import '../../shared/app_icons.dart';

typedef _Part = ({String title, PdfDest? dest, int depth});

/// The parts of a PDF with their own parts under them. A damaged file may have
/// very many.
List<_Part> _flat(List<PdfOutlineNode> nodes, [int depth = 0]) => [
  if (depth < 8)
    for (final node in nodes) ...[
      (title: node.title.trim(), dest: node.dest, depth: depth),
      ..._flat(node.children, depth + 1),
    ],
];

/// The place the user picks from [contents]; null when they pick a page number
/// or go back.
Future<PdfDest?> askPdfPart(
  BuildContext context,
  List<PdfOutlineNode> contents, {
  required int page,
  required VoidCallback onGoToPage,
}) {
  final parts = _flat(contents);
  final current = parts.lastIndexWhere(
    (part) => (part.dest?.pageNumber ?? page + 1) <= page,
  );
  return showModalBottomSheet<PdfDest>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.7,
      ),
      child: ListView.builder(
        shrinkWrap: true,
        itemCount: parts.length + 1,
        itemBuilder: (context, index) => index == 0
            ? ListTile(
                leading: Icon(AppIcons.numbers),
                title: Text(context.l10n.goToPage),
                onTap: () {
                  Navigator.pop(context);
                  onGoToPage();
                },
              )
            : _PartTile(
                part: parts[index - 1],
                isCurrent: index - 1 == current,
              ),
      ),
    ),
  );
}

class _PartTile extends StatelessWidget {
  const _PartTile({required this.part, required this.isCurrent});

  final _Part part;
  final bool isCurrent;

  @override
  Widget build(BuildContext context) => ListTile(
    dense: part.depth > 0,
    contentPadding: EdgeInsets.only(left: 16 + part.depth * 20, right: 16),
    title: Text(part.title, maxLines: 2, overflow: TextOverflow.ellipsis),
    trailing: part.dest == null ? null : Text('${part.dest!.pageNumber}'),
    selected: isCurrent,
    enabled: part.dest != null,
    onTap: () => Navigator.pop(context, part.dest),
  );
}
