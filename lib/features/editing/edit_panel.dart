import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/l10n.dart';

/// What is in the field and not in the document yet; null when it is the same.
/// The viewer puts it into the document before it saves or goes on.
class EditDraft extends ValueNotifier<String?> {
  EditDraft(super.value);

  VoidCallback? _reset;

  /// Puts the text of the document back into the field.
  void drop() {
    value = null;
    _reset?.call();
  }
}

/// A field above the keyboard for the piece of the document the user tapped.
/// The keyboard stays open when the user goes on to the next piece.
class EditPanel extends StatefulWidget {
  const EditPanel({
    super.key,
    required this.pieceId,
    required this.text,
    required this.draft,
    required this.onDone,
    this.isOneLine = false,
    this.label,
    this.keyboard,
    this.onRight,
    this.onBelow,
  });

  /// Another piece puts its [text] into the field.
  final Object pieceId;
  final String text;
  final EditDraft draft;

  /// Enter ends the editing in place of making a new line.
  final bool isOneLine;
  final String? label;

  /// For the cell of a table; null for a text that may have more lines.
  final TextInputType? keyboard;

  /// All get the new text.
  final ValueChanged<String> onDone;
  final ValueChanged<String>? onRight;
  final ValueChanged<String>? onBelow;

  @override
  State<EditPanel> createState() => _EditPanelState();
}

class _EditPanelState extends State<EditPanel> {
  late final _controller = TextEditingController.fromValue(_start);

  /// The user wants letters in a cell with a number, for a formula or a word.
  bool _wantsLetters = false;

  bool get _isCell => widget.keyboard != null;

  /// In a cell the first key replaces the old value, as in Excel.
  TextEditingValue get _start => TextEditingValue(
    text: widget.text,
    selection: TextSelection(
      baseOffset: _isCell ? 0 : widget.text.length,
      extentOffset: widget.text.length,
    ),
  );

  @override
  void didUpdateWidget(EditPanel old) {
    super.didUpdateWidget(old);
    final isSamePiece = widget.pieceId == old.pieceId;
    // The text of the same piece changes when the user takes a change back.
    if (isSamePiece && widget.text == old.text) return;
    if (widget.text != _controller.text || !isSamePiece) {
      _controller.value = _start;
    }
    if (!isSamePiece) _wantsLetters = false;
  }

  @override
  void initState() {
    super.initState();
    widget.draft._reset = _reset;
  }

  void _reset() => _controller.value = _start;

  void _onChanged(String text) =>
      widget.draft.value = text == widget.text ? null : text;

  @override
  void dispose() {
    if (widget.draft._reset == _reset) widget.draft._reset = null;
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(child: _field()),
              const SizedBox(width: 4),
              if (widget.onRight case final onRight?)
                _button(
                  context.l10n.nextRight,
                  Icons.arrow_forward_rounded,
                  onRight,
                ),
              if (widget.onBelow case final onBelow?)
                _button(
                  context.l10n.nextBelow,
                  Icons.arrow_downward_rounded,
                  onBelow,
                ),
              IconButton.filled(
                tooltip: context.l10n.done,
                onPressed: () => widget.onDone(_controller.text),
                icon: const Icon(Icons.check_rounded),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _button(String tooltip, IconData icon, ValueChanged<String> onTap) =>
      IconButton(
        tooltip: tooltip,
        onPressed: () => onTap(_controller.text),
        icon: Icon(icon),
      );

  Widget _field() {
    final onBelow = widget.onBelow;
    final hasLetters = widget.keyboard == TextInputType.text || _wantsLetters;
    return TextField(
      controller: _controller,
      autofocus: true,
      minLines: 1,
      maxLines: 6,
      onChanged: _onChanged,
      inputFormatters: [
        if (widget.isOneLine)
          FilteringTextInputFormatter.deny(
            RegExp(r'[\r\n]+'),
            replacementString: ' ',
          ),
      ],
      keyboardType: widget.isOneLine
          ? TextInputType.text
          : !_isCell
          ? TextInputType.multiline
          : hasLetters
          ? TextInputType.text
          : widget.keyboard,
      textInputAction: _isCell
          ? TextInputAction.next
          : widget.isOneLine
          ? TextInputAction.done
          : null,
      // The next cell uses the same field, so it keeps the focus.
      onEditingComplete: onBelow != null
          ? () => onBelow(_controller.text)
          : widget.isOneLine
          ? () => widget.onDone(_controller.text)
          : null,
      decoration: InputDecoration(
        labelText: widget.label,
        border: const OutlineInputBorder(),
        suffixIcon: !_isCell || hasLetters
            ? null
            : IconButton(
                tooltip: context.l10n.letters,
                onPressed: () => setState(() => _wantsLetters = true),
                icon: const Icon(Icons.abc_rounded),
              ),
      ),
    );
  }
}
