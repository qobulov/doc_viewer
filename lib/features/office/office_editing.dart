import 'package:flutter/widgets.dart';

import '../editing/text_edits.dart';

/// A paragraph or a cell that the user can change.
class EditPiece {
  const EditPiece({
    required this.id,
    required this.text,
    this.label,
    this.keyboard,
    this.right,
    this.below,
  });

  final String id;

  /// The text in the file.
  final String text;
  final String? label;

  /// Null for a text that may have more lines.
  final TextInputType? keyboard;

  /// The neighbours of a cell.
  final EditPiece Function()? right;
  final EditPiece Function()? below;
}

/// What a document needs to show while the user is changing it.
class OfficeEditing {
  const OfficeEditing({
    required this.edits,
    required this.selected,
    required this.onTap,
  });

  final TextEdits<String> edits;

  /// The id of the piece in the edit panel.
  final String? selected;
  final ValueChanged<EditPiece> onTap;
}

/// What the user looks for. After the search the place stays, without a
/// [pattern].
class OfficeSearch {
  const OfficeSearch({this.pattern, this.current});

  final RegExp? pattern;

  /// The id of the piece that the user went to.
  final String? current;
}
