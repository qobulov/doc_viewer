import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../shared/app_icons.dart';
import '../../shared/search_app_bar.dart';
import '../editing/edit_bar.dart';
import '../editing/edit_panel.dart';
import '../editing/save_dialogs.dart';
import '../editing/saves_edits.dart';
import '../editing/text_edits.dart';
import '../file_manager/local_file.dart';
import '../file_manager/recent_files.dart';
import '../viewer/text_lines.dart';
import '../viewer/viewer_message.dart';
import '../viewer/viewer_scaffold.dart';
import 'office_editing.dart';

typedef OfficeWrite = Future<void> Function({
  required String source,
  required String target,
  required Map<String, String> texts,
});

/// Shows a Word, Excel or PowerPoint document, searches in it and lets the user
/// change its texts. [read] and [write] do the slow work in another isolate.
class OfficeViewer<T extends Object> extends StatefulWidget {
  const OfficeViewer({
    super.key,
    required this.file,
    required this.recent,
    required this.hint,
    required this.read,
    this.write,
    required this.find,
    required this.show,
  });

  final LocalFile file;
  final RecentFiles recent;

  /// Tells how to edit.
  final Localized hint;
  final Future<T> Function(String path) read;

  /// Null when files of this kind can only be read.
  final OfficeWrite? write;

  /// The ids of the pieces that match, from the start to the end.
  final Future<List<String>> Function(T document, RegExp pattern) find;

  /// The editing is null while the user only reads.
  final Widget Function(T document, OfficeEditing? editing, OfficeSearch search)
  show;

  @override
  State<OfficeViewer<T>> createState() => _OfficeViewerState<T>();
}

class _OfficeViewerState<T extends Object> extends State<OfficeViewer<T>>
    with SavesEdits {
  /// Changes when the user saves an edited copy.
  late var _file = widget.file;
  T? _document;
  bool _hasFailed = false;

  final _edits = TextEdits<String>();
  bool _isEditing = false;
  bool _isReloading = false;
  EditPiece? _selected;
  final _draft = EditDraft(null);

  bool _isSearching = false;
  String _query = '';
  List<String> _matches = const [];
  int _match = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _edits.dispose();
    _draft.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    T? document;
    try {
      document = await widget.read(_file.path);
    } catch (_) {
      // Shown in place of the document.
    }
    if (!mounted) return;
    setState(() {
      _document = document;
      _hasFailed = document == null;
    });
  }

  // --- Search ---

  Future<void> _search(String query) async {
    setState(() => _query = query);
    final matches = query.isEmpty
        ? const <String>[]
        : await widget.find(_document!, searchPattern(query));
    // The user may have typed something else in the meantime.
    if (!mounted || query != _query) return;
    setState(() {
      _matches = matches;
      _match = 0;
    });
  }

  void _closeSearch() => setState(() {
    _isSearching = false;
    _query = '';
  });

  void _goToMatch(int step) =>
      setState(() => _match = (_match + step) % _matches.length);

  String get _searchStatus {
    if (_query.isEmpty) return '';
    return _matches.isEmpty ? '0' : '${_match + 1} / ${_matches.length}';
  }

  // --- Editing ---

  bool get _isBusy => isSaving || _isReloading;

  void _startEditing() => setState(() => _isEditing = true);

  Future<void> _close() async {
    if (_isBusy) return;
    final hasChanges = !_edits.isEmpty || _draft.value != null;
    if (hasChanges && !await confirmDiscard(context)) return;
    if (mounted) _endEditing();
  }

  void _endEditing() {
    setState(() {
      _isEditing = false;
      _selected = null;
    });
    _draft.value = null;
    _edits.clear();
  }

  void _select(EditPiece? piece) {
    if (_isBusy) return;
    _takeDraft();
    setState(() => _selected = piece);
  }

  /// What the user has typed counts without the button too.
  void _takeDraft() {
    final (piece, text) = (_selected, _draft.value);
    if (piece != null && text != null) _change(piece, text);
  }

  void _change(EditPiece piece, String text) {
    _draft.value = null;
    if (text != (_edits[piece.id] ?? piece.text)) _edits.change(piece.id, text);
  }

  void _undo() => _draft.value == null ? _edits.undo() : _draft.drop();

  Future<void> _save() {
    _takeDraft();
    final source = _file.path;
    final texts = {..._edits.texts};
    setState(() => _selected = null);
    return saveEdits(
      file: _file,
      recent: widget.recent,
      write: (target) =>
          widget.write!(source: source, target: target, texts: texts),
      onSaved: _reload,
    );
  }

  /// The changes stay on the screen until the new file is read.
  Future<void> _reload(LocalFile saved) async {
    _file = saved;
    _isReloading = true;
    await _load();
    if (!mounted) return;
    _isReloading = false;
    _endEditing();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_edits, _draft]),
    builder: (context, _) => ViewerScaffold(
      file: _file,
      actions: [
        if (_document != null) ...[
          if (widget.write != null)
            IconButton(
              tooltip: context.l10n.edit,
              onPressed: _startEditing,
              icon: Icon(AppIcons.edit),
            ),
          IconButton(
            tooltip: context.l10n.search,
            onPressed: () => setState(() => _isSearching = true),
            icon: Icon(AppIcons.search),
          ),
        ],
      ],
      modeBar: _isEditing
          ? _editBar()
          : _isSearching
          ? _searchBar()
          : null,
      onCloseMode: _isEditing ? _close : _closeSearch,
      body: _body(),
    ),
  );

  EditBar _editBar() => EditBar(
    hint: widget.hint(context.l10n),
    isSaving: _isBusy,
    onClose: _close,
    onUndo: _edits.isEmpty && _draft.value == null ? null : _undo,
    onSave: _edits.isEmpty && _draft.value == null ? null : _save,
  );

  SearchAppBar _searchBar() {
    final hasMatches = _query.isNotEmpty && _matches.isNotEmpty;
    return SearchAppBar(
      status: _searchStatus,
      onChanged: _search,
      onClose: _closeSearch,
      onPrevious: hasMatches ? () => _goToMatch(-1) : null,
      onNext: hasMatches ? () => _goToMatch(1) : null,
    );
  }

  Widget _body() {
    if (_hasFailed) {
      return ViewerMessage(
        icon: AppIcons.errorOutline,
        title: context.l10n.cannotOpenFile,
        detail: context.l10n.officeMaybeProtected,
      );
    }
    final document = _document;
    if (document == null) {
      return const Center(child: CircularProgressIndicator.adaptive());
    }
    final editing = OfficeEditing(
      edits: _edits,
      selected: _selected?.id,
      onTap: _select,
    );
    final search = OfficeSearch(
      pattern: _query.isEmpty ? null : searchPattern(_query),
      current: _matches.elementAtOrNull(_match),
    );
    return Column(
      children: [
        Expanded(
          child: widget.show(document, _isEditing ? editing : null, search),
        ),
        if (_selected case final piece?) _panel(piece),
      ],
    );
  }

  Widget _panel(EditPiece piece) => EditPanel(
    pieceId: piece.id,
    text: _edits[piece.id] ?? piece.text,
    draft: _draft,
    label: piece.label,
    keyboard: piece.keyboard,
    onDone: (_) => _select(null),
    onRight: piece.right == null ? null : (_) => _select(piece.right!()),
    onBelow: piece.below == null ? null : (_) => _select(piece.below!()),
  );
}
