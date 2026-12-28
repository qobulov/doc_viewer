import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/l10n.dart';
import '../../shared/anchored_list.dart';
import '../../shared/app_icons.dart';
import '../../shared/search_app_bar.dart';
import '../editing/edit_bar.dart';
import '../editing/edit_panel.dart';
import '../editing/save_dialogs.dart';
import '../editing/saves_edits.dart';
import '../editing/text_edits.dart';
import '../file_manager/local_file.dart';
import '../file_manager/recent_files.dart';
import '../markdown/markdown_reader.dart';
import '../markdown/markdown_view.dart';
import 'html_page.dart';
import 'link_offer.dart';
import 'text_lines.dart';
import 'viewer_message.dart';
import 'viewer_scaffold.dart';

const _textStyle = TextStyle(fontSize: 16, height: 1.6);

/// Lines of prose that are longer than this are hard to follow.
const _textWidth = 760.0;

/// Letters of the same width keep the columns of code under each other.
const _codeStyle = TextStyle(
  fontSize: 13.5,
  height: 1.5,
  fontFamily: 'monospace',
);

class TextViewer extends StatefulWidget {
  const TextViewer({super.key, required this.file, required this.recent});

  /// A longer text makes a text field slow, so it is edited line by line.
  static const maxFieldBytes = 100 * 1024;

  final LocalFile file;
  final RecentFiles recent;

  @override
  State<TextViewer> createState() => _TextViewerState();
}

class _TextViewerState extends State<TextViewer> with SavesEdits {
  /// Changes when the user saves an edited copy.
  late var _file = widget.file;
  List<String>? _lines;

  /// Null for a file that is not Markdown.
  List<MdBlock>? _blocks;
  Object? _error;

  /// An HTML file is shown as a page until the user asks for its code.
  late bool _isPage = _file.isWebPage;

  bool _isSearching = false;
  String _query = '';
  List<int> _matches = const [];
  int _match = 0;

  /// Editing the whole text; null otherwise.
  TextEditingController? _field;
  String _fieldStart = '';

  /// Editing line by line; null otherwise.
  TextEdits<int>? _edits;
  int? _editedLine;
  final _draft = EditDraft(null);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _field?.dispose();
    _edits?.dispose();
    _draft.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    List<String>? lines;
    List<MdBlock>? blocks;
    Object? error;
    try {
      lines = await readLines(_file.path);
      if (_file.isMarkdown && _file.size <= maxMarkdownBytes) {
        blocks = await _parse(lines);
      }
    } catch (e) {
      error = e;
    }
    if (!mounted) return;
    setState(() {
      _lines = lines;
      _blocks = blocks;
      _error = error;
    });
  }

  /// A file the parser cannot read is still a text.
  static Future<List<MdBlock>?> _parse(List<String> lines) async {
    try {
      return await readMarkdown(lines);
    } catch (_) {
      return null;
    }
  }

  void _copyLink(String link) {
    Clipboard.setData(ClipboardData(text: link));
    showMessage((l10n) => l10n.copiedLink(link));
  }

  /// A page can open a link by itself, so it must not reach the clipboard
  /// without a tap.
  void _offerLink(String link) => offerLink(context, link);

  bool get _isCut => _file.size > maxTextBytes;

  Future<void> _search(String query) async {
    setState(() => _query = query);
    final matches = query.isEmpty
        ? const <int>[]
        : await findLines(
            _blocks?.map((block) => block.text).toList() ?? _lines!,
            query,
          );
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

  TextStyle get _style => switch (_file.category) {
    FileCategory.code || FileCategory.other => _codeStyle,
    _ when const {'json', 'xml'}.contains(_file.extension) => _codeStyle,
    _ => _textStyle,
  };

  /// Code has long lines, which need the whole screen.
  double get _maxWidth => _style == _textStyle ? _textWidth : double.infinity;

  bool get _isEditing => _field != null || _edits != null;

  bool get _hasChanges =>
      _edits?.isEmpty == false ||
      _draft.value != null ||
      (_field != null && _field!.text != _fieldStart);

  Future<void> _startEditing() async {
    try {
      if (_file.size > TextViewer.maxFieldBytes) {
        await checkEditable(_file.path);
        if (!mounted) return;
        // The places of the matches are not lines in a Markdown page.
        if (_blocks != null) _matches = const [];
        setState(() => _edits = TextEdits());
        return;
      }
      final text = await readForEditing(_file.path);
      if (!mounted) return;
      setState(() {
        _fieldStart = text;
        _field = TextEditingController.fromValue(
          // Starts at the top, not at the end.
          TextEditingValue(
            text: text,
            selection: const TextSelection.collapsed(offset: 0),
          ),
        );
      });
    } on DamagedTextException {
      showMessage((l10n) => l10n.lossyCharacters);
    }
  }

  Future<void> _closeEditing() async {
    if (isSaving) return;
    if (_hasChanges && !await confirmDiscard(context)) return;
    _endEditing();
  }

  void _endEditing() {
    if (!mounted) return;
    final old = [_field, _edits];
    setState(() {
      _field = null;
      _edits = null;
      _editedLine = null;
    });
    _draft.value = null;
    // After the frame that takes the field off the screen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final notifier in old) {
        notifier?.dispose();
      }
    });
  }

  void _selectLine(int? line) {
    _takeDraft();
    setState(() => _editedLine = line);
  }

  /// What the user has typed counts without the button too.
  void _takeDraft() {
    final (line, text) = (_editedLine, _draft.value);
    _draft.value = null;
    if (line != null && text != null) _edits!.change(line, text);
  }

  void _undoLine() => _draft.value == null ? _edits!.undo() : _draft.drop();

  Future<void> _save() {
    _takeDraft();
    final source = _file.path;
    final text = _field?.text;
    final changes = _edits?.texts;
    return saveEdits(
      file: _file,
      recent: widget.recent,
      write: (target) => text != null
          ? writeText(source: source, target: target, text: text)
          : writeChangedLines(
              source: source,
              target: target,
              changes: changes!,
            ),
      onSaved: (saved) {
        _file = saved;
        _endEditing();
        _load();
      },
    );
  }

  PreferredSizeWidget _editBar() => PreferredSize(
    preferredSize: Size.fromHeight(kToolbarHeight + (isSaving ? 4 : 0)),
    child: ListenableBuilder(
      listenable: Listenable.merge([_field, _edits, _draft]),
      builder: (context, _) => EditBar(
        hint: _field != null
            ? context.l10n.typeInTextHint
            : context.l10n.tapLineHint,
        isSaving: isSaving,
        onClose: _closeEditing,
        onUndo: _edits != null && _hasChanges ? _undoLine : null,
        onSave: _hasChanges ? _save : null,
      ),
    ),
  );

  Widget _textField() => LayoutBuilder(
    builder: (_, constraints) =>
        _fieldWithSides(16 + max(0, (constraints.maxWidth - _maxWidth) / 2)),
  );

  Widget _fieldWithSides(double side) => TextField(
    controller: _field,
    readOnly: isSaving,
    autofocus: true,
    expands: true,
    maxLines: null,
    autocorrect: false,
    textAlignVertical: TextAlignVertical.top,
    style: _style,
    decoration: InputDecoration(
      border: InputBorder.none,
      contentPadding: EdgeInsets.symmetric(horizontal: side),
    ),
  );

  Widget _editableLines() => Column(
    children: [
      Expanded(
        child: ListenableBuilder(
          listenable: _edits!,
          builder: (context, _) => _LineList(
            lines: _lines!,
            style: _style,
            maxWidth: _maxWidth,
            changes: _edits!,
            highlight: null,
            start: _matches.isEmpty ? 0 : _matches[_match],
            onTap: _selectLine,
          ),
        ),
      ),
      if (_editedLine case final line?)
        ListenableBuilder(
          listenable: _edits!,
          builder: (context, _) => EditPanel(
            pieceId: line,
            label: context.l10n.lineNumber(line + 1),
            text: _edits![line] ?? _lines![line],
            draft: _draft,
            onDone: (_) => _selectLine(null),
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final hasMatches = _query.isNotEmpty && _matches.isNotEmpty;
    return ViewerScaffold(
      file: _file,
      actions: [
        if (_lines != null) ...[
          if (_file.isWebPage)
            IconButton(
              tooltip: _isPage ? context.l10n.showCode : context.l10n.showPage,
              onPressed: () => setState(() => _isPage = !_isPage),
              icon: Icon(_isPage ? AppIcons.code : AppIcons.web),
            ),
          if (!_isCut)
            IconButton(
              tooltip: context.l10n.edit,
              onPressed: _startEditing,
              icon: Icon(AppIcons.edit),
            ),
          IconButton(
            tooltip: context.l10n.search,
            onPressed: () => setState(() {
              _isSearching = true;
              // The search is in the code.
              _isPage = false;
            }),
            icon: Icon(AppIcons.search),
          ),
        ],
      ],
      modeBar: _isEditing
          ? _editBar()
          : !_isSearching
          ? null
          : SearchAppBar(
              status: _searchStatus,
              onChanged: _search,
              onClose: _closeSearch,
              onPrevious: hasMatches ? () => _goToMatch(-1) : null,
              onNext: hasMatches ? () => _goToMatch(1) : null,
            ),
      onCloseMode: _isEditing ? _closeEditing : _closeSearch,
      body: _body(),
    );
  }

  Widget _body() {
    if (_field != null) return _textField();
    if (_edits != null) return _editableLines();
    if (_error != null) {
      return ViewerMessage(title: context.l10n.cannotOpenFile);
    }
    final lines = _lines;
    if (lines == null) {
      return const Center(child: CircularProgressIndicator.adaptive());
    }
    if (_isPage) {
      return HtmlPage(
        key: ValueKey(_file.path),
        path: _file.path,
        isPicture: _file.extension == 'svg',
        onLink: _offerLink,
      );
    }
    final blocks = _blocks;
    if (blocks != null) {
      return MarkdownView(
        blocks: blocks,
        highlight: _query.isEmpty ? null : searchPattern(_query),
        start: _matches.isEmpty ? 0 : _matches[_match],
        onLink: _copyLink,
      );
    }
    final list = _LineList(
      lines: lines,
      style: _style,
      maxWidth: _maxWidth,
      highlight: _query.isEmpty ? null : searchPattern(_query),
      // Stays at the last match when the search is closed.
      start: _matches.isEmpty ? 0 : _matches[_match],
    );
    if (!_isCut) return list;
    return Column(
      children: [
        ColoredBox(
          color: Theme.of(context).colorScheme.secondaryContainer,
          child: SizedBox(
            width: double.infinity,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(context.l10n.onlyStartShown),
            ),
          ),
        ),
        Expanded(child: list),
      ],
    );
  }
}

class _LineList extends StatelessWidget {
  const _LineList({
    required this.lines,
    required this.style,
    required this.highlight,
    required this.start,
    required this.maxWidth,
    this.changes,
    this.onTap,
  });

  final List<String> lines;
  final TextStyle style;
  final RegExp? highlight;
  final int start;
  final double maxWidth;
  final TextEdits<int>? changes;
  final ValueChanged<int>? onTap;

  @override
  Widget build(BuildContext context) {
    final list = AnchoredList(
      itemCount: lines.length,
      itemBuilder: (context, index) => _line(context, index),
      start: start,
      target: start,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      maxWidth: maxWidth,
    );
    return onTap == null ? SelectionArea(child: list) : list;
  }

  Widget _line(BuildContext context, int index) {
    final change = changes?[index];
    final text = Text.rich(
      TextSpan(children: _spans(context, change ?? lines[index])),
      style: style,
    );
    if (onTap == null) return text;
    return InkWell(
      onTap: () => onTap!(index),
      child: ColoredBox(
        color: change == null
            ? Colors.transparent
            : Theme.of(context).colorScheme.secondaryContainer,
        child: SizedBox(width: double.infinity, child: text),
      ),
    );
  }

  List<TextSpan> _spans(BuildContext context, String line) {
    final pattern = highlight;
    if (pattern == null) return [TextSpan(text: line)];
    final colors = Theme.of(context).colorScheme;
    final spans = <TextSpan>[];
    var end = 0;
    for (final match in pattern.allMatches(line)) {
      spans.add(TextSpan(text: line.substring(end, match.start)));
      spans.add(
        TextSpan(
          text: match[0],
          style: TextStyle(
            color: colors.onTertiaryContainer,
            backgroundColor: colors.tertiaryContainer,
          ),
        ),
      );
      end = match.end;
    }
    return [...spans, TextSpan(text: line.substring(end))];
  }
}
