import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../shared/adaptive.dart';
import 'folder_entry.dart';

/// The new name, or null when cancelled or unchanged.
Future<String?> askNewName(
  BuildContext context,
  FolderEntry entry,
  Iterable<String> siblings,
) => showAdaptiveDialog<String>(
  context: context,
  builder: (_) => _NameDialog(
    title: context.l10n.rename,
    action: context.l10n.rename,
    entry: entry,
    siblings: siblings,
  ),
);

/// The name of a new folder, or null when cancelled.
Future<String?> askFolderName(
  BuildContext context,
  Iterable<String> siblings,
) => showAdaptiveDialog<String>(
  context: context,
  builder: (_) => _NameDialog(
    title: context.l10n.newFolder,
    action: context.l10n.create,
    entry: null,
    siblings: siblings,
  ),
);

Future<bool> confirmDelete(
  BuildContext context,
  List<FolderEntry> entries,
) async {
  final title = entries.length == 1
      ? context.l10n.deleteNamed(entries.single.name)
      : context.l10n.deleteItems(entries.length);
  final hasFolder = entries.any((entry) => entry.isFolder);
  return confirm(
    context,
    title: title,
    detail: hasFolder
        ? context.l10n.deleteFolderWarning
        : context.l10n.deleteWarning,
    yes: context.l10n.delete,
  );
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({
    required this.title,
    required this.action,
    required this.entry,
    required this.siblings,
  });

  final String title;
  final String action;

  /// Null for something new.
  final FolderEntry? entry;
  final Iterable<String> siblings;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _controller = TextEditingController(text: _oldName)
    ..selection = TextSelection(baseOffset: 0, extentOffset: _baseLength);
  Localized? _problem;

  /// The extension stays unselected, so typing does not replace it.
  int get _baseLength {
    final extension = widget.entry?.extension ?? '';
    return extension.isEmpty
        ? _oldName.length
        : _oldName.length - extension.length - 1;
  }

  String get _oldName => widget.entry?.name ?? '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isNotEmpty && name == _oldName) return Navigator.pop(context);
    final problem = nameProblem(name, widget.siblings);
    if (problem == null) return Navigator.pop(context, name);
    setState(() => _problem = problem);
  }

  @override
  Widget build(BuildContext context) => InputDialog(
    title: widget.title,
    action: widget.action,
    controller: _controller,
    problem: _problem?.call(context.l10n),
    onSubmit: _submit,
  );
}
