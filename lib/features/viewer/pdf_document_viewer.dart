import 'dart:async';

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../l10n/l10n.dart';
import '../../shared/kept_values.dart';
import '../../shared/pdf_file.dart' show isSignedPdf;
import '../../shared/search_app_bar.dart';
import '../editing/edit_bar.dart';
import '../editing/edit_panel.dart';
import '../editing/save_dialogs.dart';
import '../editing/saves_edits.dart';
import '../file_manager/local_file.dart';
import '../file_manager/recent_files.dart';
import '../found_text/found_text_page.dart';
import '../found_text/pdf_page_text.dart';
import '../found_text/picture_text.dart';
import '../found_text/scanned_page.dart';
import '../pdf_markup/markup_layer.dart';
import '../pdf_markup/markup_session.dart';
import '../pdf_markup/markup_toolbar.dart';
import '../pdf_markup/pdf_writer.dart';
import '../pdf_markup/signature.dart';
import '../pdf_markup/signature_pad.dart';
import '../pdf_text/pdf_text_session.dart';
import '../pdf_text/text_layer.dart';
import 'link_offer.dart';
import 'pdf_contents.dart';
import 'pdf_dialogs.dart';
import 'pdf_pictures.dart';
import 'viewer_message.dart';
import 'viewer_scaffold.dart';

const _invertColors = ColorFilter.matrix(<double>[
  -1, 0, 0, 0, 255, //
  0, -1, 0, 0, 255, //
  0, 0, -1, 0, 255, //
  0, 0, 0, 1, 0,
]);

class PdfDocumentViewer extends StatefulWidget {
  const PdfDocumentViewer({
    super.key,
    required this.file,
    required this.recent,
  });

  final LocalFile file;

  final RecentFiles recent;

  @override
  State<PdfDocumentViewer> createState() => _PdfDocumentViewerState();
}

class _PdfDocumentViewerState extends State<PdfDocumentViewer>
    with SavesEdits, WidgetsBindingObserver {
  static const _signatures = SignatureStore();

  final _controller = PdfViewerController();

  /// Changes when the user saves a marked copy.
  late var _file = widget.file;

  /// Null when the user only reads.
  MarkupSession? _markup;

  /// Null when the text is not being changed.
  PdfTextSession? _text;
  final _draft = EditDraft(null);

  /// Null when the pages are not dark.
  PdfPictures? _pictures;
  String? _password;

  /// The marked copy opens without asking for the password again.
  bool _reusePassword = false;
  late final _search = PdfTextSearchSession(_controller)
    ..addListener(_onSearchChanged);

  /// Null until the document is open.
  final _page = ValueNotifier<int?>(null);
  Timer? _reading;
  bool _isReady = false;
  bool _isSearching = false;

  bool get _isNight => _pictures != null;
  bool get _isEditing => _markup != null || _text != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _text?.dispose();
    _draft.dispose();
    _pictures?.dispose();
    _reading?.cancel();
    _search.dispose();
    _markup?.dispose();
    _page.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    if (mounted) setState(() {});
  }

  /// The parts of the document; empty when it has no contents.
  List<PdfOutlineNode> _contents = const [];

  /// A change breaks an electronic signature, so the original is not replaced.
  bool _isSigned = false;

  static const _darkKey = 'darkPages';

  void _onReady(PdfDocument document, PdfViewerController controller) {
    _page.value = controller.pageNumber;
    setState(() => _isReady = true);
    if (!_isNight && KeptValues.instance.get<bool>(_darkKey) == true) {
      _setNight(true);
    }
    unawaited(_readMore(document));
  }

  Future<void> _readMore(PdfDocument document) async {
    try {
      final contents = await document.loadOutline();
      final signed = await isSignedPdf(_file.path, _password);
      if (!mounted) return;
      setState(() {
        _contents = contents;
        _isSigned = signed;
      });
    } catch (_) {
      // The pages can be read without them.
    }
  }

  Future<void> _showContents() async {
    final dest = await askPdfPart(
      context,
      _contents,
      page: _page.value ?? 1,
      onGoToPage: _goToPage,
    );
    if (dest != null && mounted) await _controller.goToDest(dest);
  }

  void _onLink(PdfLink link) {
    if (link.dest case final dest?) {
      unawaited(_controller.goToDest(dest));
    } else if (link.url case final url?) {
      offerLink(context, '$url');
    }
  }

  void _toggleNight() {
    KeptValues.instance.set(_darkKey, !_isNight);
    _setNight(!_isNight);
  }

  void _warnSigned() {
    if (_isSigned) showMessage((l10n) => l10n.pdfSigned);
  }

  void _onPageChanged(int? page) {
    if (page == null) return;
    _page.value = page;
    _reading?.cancel();
    _reading = Timer(
      const Duration(milliseconds: 500),
      () => widget.recent.savePage(_file, page),
    );
  }

  void _find(String text) => text.isEmpty
      ? _search.resetTextSearch()
      : _search.startTextSearch(text, searchImmediately: true);

  void _closeSearch() {
    _search.resetTextSearch();
    setState(() => _isSearching = false);
  }

  Future<void> _goToPage() async {
    final page = await askPageNumber(context, _controller.pageCount);
    if (page != null) await _controller.goToPage(pageNumber: page);
  }

  Future<String?> _givePassword() async {
    if (_reusePassword) {
      _reusePassword = false;
      return _password;
    }
    return _password = await askPassword(
      context,
      title: context.l10n.pdfProtected,
    );
  }

  void _setNight(bool isNight) {
    final old = _pictures;
    setState(() {
      _pictures = isNight
          ? (PdfPictures(_file.path, _password)..addListener(_repaint))
          : null;
    });
    old?.dispose();
  }

  void _repaint() {
    if (mounted && _controller.isReady) _controller.invalidate();
  }

  // --- Changing the text ---

  void _startText() {
    // The bit of a PDF that allows to change its content.
    final permissions = _controller.document.permissions?.permissions;
    if (permissions != null && permissions & 8 == 0) return _refuse();
    _warnSigned();
    setState(() {
      _text = PdfTextSession(
        (path: _file.path, password: _password),
        onRefused: () => showMessage((l10n) => l10n.pdfWouldBreak),
      )..addListener(_onTextChanged);
    });
  }

  void _onTextChanged() {
    if (!mounted) return;
    setState(() {});
    _repaint();
  }

  Future<void> _selectText(int page, PdfPoint point) async {
    final text = _text;
    if (text == null || text.isBusy || isSaving) return;
    await _takeDraft();
    if (!mounted) return;
    try {
      final line = await text.select(page, point);
      if (line != null && !line.canChange) {
        showMessage((l10n) => l10n.pdfTextInPicture);
      } else if (line == null && (await text.linesOf(page)).isEmpty) {
        showMessage((l10n) => l10n.pdfPageIsPicture);
      }
    } catch (_) {
      showMessage((l10n) => l10n.pdfTextUnreadable);
    }
    _showSelected();
  }

  /// The keyboard has opened or closed.
  @override
  void didChangeMetrics() => _showSelected();

  void _showSelected() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final selected = _text?.selected;
    if (!mounted || selected == null || !_controller.isReady) return;
    final page = selected.place.page;
    _controller.ensureVisible(
      selected.box.toRectInDocument(
        page: _controller.pages[page - 1],
        pageRect: _controller.layout.pageLayouts[page - 1],
      ),
      margin: 16,
    );
  });

  Future<void> _closeText() async {
    final text = _text;
    if (text == null || isSaving) return;
    final hasChanges = !text.isEmpty || _draft.value != null;
    if (hasChanges && !await confirmDiscard(context)) return;
    _endText();
  }

  void _endText() {
    final text = _text;
    if (!mounted || text == null) return;
    setState(() => _text = null);
    _draft.value = null;
    _repaint();
    // After the frame that takes the layer off the screen.
    WidgetsBinding.instance.addPostFrameCallback((_) => text.dispose());
  }

  /// What the user has typed counts without the button too.
  Future<void> _takeDraft() async {
    final (text, draft) = (_text, _draft.value);
    _draft.value = null;
    if (draft != null && text?.selected != null) {
      await text!.changeSelected(draft);
    }
  }

  void _undoText() => _draft.value == null ? _text?.undo() : _draft.drop();

  Future<void> _saveText() async {
    await _takeDraft();
    final text = _text;
    // The change may have been refused.
    if (!mounted || text == null || text.isEmpty) return;
    await saveEdits(
      file: _file.copyWith(page: _page.value),
      recent: widget.recent,
      canReplace: !_isSigned,
      write: text.writeTo,
      onSaved: (saved) {
        _openSaved(saved);
        _endText();
      },
    );
  }

  void _openSaved(LocalFile saved) {
    _reusePassword = _password != null;
    setState(() => _file = saved);
    if (_isNight) _setNight(true);
  }

  void _paintChanged(Canvas canvas, Rect pageRect, PdfPage page) {
    final image = _text?.imageOf(page.pageNumber);
    if (image == null) return;
    canvas.drawImageRect(
      image,
      Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
      pageRect,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  Future<void> _showPageText() async {
    if (_controller.document.permissions?.allowsCopying == false) {
      return showMessage((l10n) => l10n.pdfCopyForbidden);
    }
    final number = _controller.pageNumber ?? 1;
    final page = _controller.pages[number - 1];
    final name = '${_file.baseName} $number';
    final text = await textOfPage(page, path: _file.path, password: _password);
    if (!mounted) return;
    if (text != null) {
      return showFoundText(context, name: name, text: text);
    }
    if (!PictureText.isAvailable) {
      return showMessage((l10n) => l10n.scannedNotYet);
    }
    await showScannedPage(context, name: name, page: page);
  }

  // --- Marking ---

  void _refuse() => showMessage((l10n) => l10n.pdfChangesForbidden);

  void _startMarking() {
    if (_controller.document.permissions?.allowsModifyAnnotations == false) {
      return _refuse();
    }
    _warnSigned();
    setState(() => _markup = MarkupSession(loadCharacters: _characterBoxes));
  }

  Future<List<Rect>> _characterBoxes(int pageNumber) async {
    final page = _controller.pages[pageNumber - 1];
    final text = await page.loadStructuredText();
    return [for (final box in text.charRects) box.toRect(page: page)];
  }

  Future<void> _closeMarking() async {
    final markup = _markup;
    if (markup == null || isSaving) return;
    if (!markup.isEmpty && !await confirmDiscard(context)) return;
    _endMarking();
  }

  void _endMarking() {
    final markup = _markup;
    if (!mounted || markup == null) return;
    setState(() => _markup = null);
    // After the frame that takes the tools off the screen.
    WidgetsBinding.instance.addPostFrameCallback((_) => markup.dispose());
  }

  Future<void> _sign({bool redraw = false}) async {
    var signature = redraw ? null : await _signatures.load();
    if (signature == null) {
      if (!mounted) return;
      signature = await drawSignature(context);
      if (signature == null) return;
      await _signatures.save(signature);
    }
    final markup = _markup;
    if (markup == null) return;
    if (redraw) markup.undo();
    final number = _controller.pageNumber ?? 1;
    final visible = PageOnScreen(_controller, number).visiblePart;
    markup.placeSignature(signature, number, visible);
  }

  Future<void> _save() {
    final file = _file.copyWith(page: _page.value);
    final pages = _controller.pages;
    final paths = [
      for (final mark in _markup!.marks)
        ...mark.toPdfPaths(pages[mark.pageNumber - 1]),
    ];
    return saveEdits(
      file: file,
      recent: widget.recent,
      canReplace: !_isSigned,
      write: (target) => writePathsToPdf(
        source: file.path,
        target: target,
        password: _password,
        paths: paths,
      ),
      onSaved: (saved) {
        _openSaved(saved);
        _endMarking();
      },
    );
  }

  String get _searchStatus {
    if (_search.pattern == null) return '';
    final total = _search.matches.length;
    if (total == 0) return _search.isSearching ? '…' : '0';
    return '${(_search.currentIndex ?? 0) + 1} / $total';
  }

  @override
  Widget build(BuildContext context) {
    final markup = _markup;
    return ViewerScaffold(
      file: _file,
      subtitle: _isReady ? _pageLabel() : null,
      onTitleTap: !_isReady
          ? null
          : _contents.isEmpty
          ? _goToPage
          : _showContents,
      actions: [
        if (_isReady) ...[
          if (_contents.isNotEmpty && MediaQuery.sizeOf(context).width >= 600)
            _contentsButton(),
          PopupMenuButton(
            tooltip: context.l10n.edit,
            icon: const Icon(Icons.edit_rounded),
            onSelected: (start) => start(),
            itemBuilder: (_) => [
              _editItem(
                context.l10n.changeText,
                Icons.text_fields_rounded,
                _startText,
              ),
              _editItem(
                context.l10n.markAndSign,
                Icons.draw_rounded,
                _startMarking,
              ),
              _editItem(
                context.l10n.getText,
                Icons.document_scanner_rounded,
                _showPageText,
              ),
            ],
          ),
          IconButton(
            tooltip: context.l10n.search,
            onPressed: () => setState(() => _isSearching = true),
            icon: const Icon(Icons.search_rounded),
          ),
          IconButton(
            tooltip: _isNight
                ? context.l10n.normalColors
                : context.l10n.darkPages,
            onPressed: _toggleNight,
            icon: Icon(
              _isNight ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
            ),
          ),
        ],
      ],
      modeBar: _text != null
          ? _textBar(_text!)
          : markup != null
          ? PreferredSize(
              preferredSize: const Size.fromHeight(kToolbarHeight),
              child: ListenableBuilder(
                listenable: markup,
                builder: (context, _) => EditBar(
                  hint: context.l10n.twoFingersHint,
                  isSaving: isSaving,
                  onClose: _closeMarking,
                  onUndo: markup.isEmpty ? null : markup.undo,
                  onSave: markup.isEmpty ? null : _save,
                ),
              ),
            )
          : !_isSearching
          ? null
          : SearchAppBar(
              status: _searchStatus,
              onChanged: _find,
              onClose: _closeSearch,
              onPrevious: _search.hasMatches ? _search.goToPrevMatch : null,
              onNext: _search.hasMatches ? _search.goToNextMatch : null,
            ),
      onCloseMode: _text != null
          ? _closeText
          : markup != null
          ? _closeMarking
          : _closeSearch,
      bottomBar: markup == null
          ? null
          : MarkupToolbar(session: markup, onSign: _sign),
      body: Column(
        children: [
          Expanded(child: _viewer()),
          if (_text?.selected case final selected?)
            EditPanel(
              pieceId: selected.place,
              text: _text!.selectedText,
              draft: _draft,
              isOneLine: true,
              onDone: (text) {
                _draft.value = null;
                _text!.changeSelected(text);
              },
            ),
        ],
      ),
    );
  }

  /// In the title too, which has more room for a finger on a phone.
  Widget _contentsButton() => IconButton(
    tooltip: context.l10n.contents,
    onPressed: _showContents,
    icon: const Icon(Icons.toc_rounded),
  );

  PopupMenuItem<VoidCallback> _editItem(
    String label,
    IconData icon,
    VoidCallback start,
  ) => PopupMenuItem(
    value: start,
    child: ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon),
      title: Text(label),
    ),
  );

  PreferredSizeWidget _textBar(PdfTextSession text) => PreferredSize(
    preferredSize: Size.fromHeight(
      kToolbarHeight + (isSaving || text.isBusy ? 4 : 0),
    ),
    child: ValueListenableBuilder(
      valueListenable: _draft,
      builder: (context, draft, _) {
        final hasChanges = !text.isEmpty || draft != null;
        return EditBar(
          hint: context.l10n.tapLineHint,
          isSaving: isSaving || text.isBusy,
          onClose: _closeText,
          onUndo: hasChanges ? _undoText : null,
          onSave: hasChanges ? _saveText : null,
        );
      },
    ),
  );

  Widget _viewer() => PdfViewer.file(
    _file.path,
    controller: _controller,
    initialPageNumber: _file.page,
    passwordProvider: _givePassword,
    params: PdfViewerParams(
      backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
      pageImageColorFilter: _isNight && !_isEditing ? _invertColors : null,
      textSelectionParams: PdfTextSelectionParams(enabled: !_isEditing),
      onViewerReady: _onReady,
      linkHandlerParams: _isEditing
          ? null
          : PdfLinkHandlerParams(
              onLinkTap: _onLink,
              linkColor: Colors.transparent,
            ),
      onPageChanged: _onPageChanged,
      pagePaintCallbacks: [
        if (_pictures != null && !_isEditing) _pictures!.paint,
        if (_text != null) _paintChanged,
        _search.pageTextMatchPaintCallback,
      ],
      viewerOverlayBuilder: _overlays,
      loadingBannerBuilder: _loading,
      errorBannerBuilder: _failure,
    ),
  );

  Widget _pageLabel() => ValueListenableBuilder(
    valueListenable: _page,
    builder: (context, page, _) => Text(
      context.l10n.pageOf(page ?? 1, _controller.pageCount),
      semanticsLabel: context.l10n.pageOfGo(page ?? 1, _controller.pageCount),
      style: Theme.of(context).textTheme.bodySmall
          ?.copyWith(color: Theme.of(context).colorScheme.primary),
    ),
  );

  List<Widget> _overlays(BuildContext context, Size size, _) => [
    if (_text case final text?)
      TextLayer(session: text, controller: _controller, onTap: _selectText),
    if (_markup case final markup?)
      IgnorePointer(
        ignoring: isSaving,
        child: MarkupLayer(
          session: markup,
          controller: _controller,
          onRedrawSignature: () => _sign(redraw: true),
        ),
      ),
    PdfViewerScrollThumb(
      controller: _controller,
      thumbSize: const Size(52, 40),
      thumbBuilder: (context, _, page, _) => _PageThumb(page: page),
    ),
  ];

  Widget _loading(BuildContext _, int _, int? _) =>
      const Center(child: CircularProgressIndicator());

  Widget _failure(BuildContext _, Object error, StackTrace? _, _) =>
      ViewerMessage(
        title: context.l10n.cannotOpenPdf,
        detail: error is PdfPasswordException
            ? context.l10n.protectedWithPassword
            : context.l10n.maybeDamaged,
      );
}

/// Dragged along the right edge to move through a long document.
class _PageThumb extends StatelessWidget {
  const _PageThumb({required this.page});

  final int? page;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.primary,
        borderRadius: const BorderRadius.horizontal(left: Radius.circular(20)),
      ),
      child: Center(
        child: Text('${page ?? ''}', style: TextStyle(color: colors.onPrimary)),
      ),
    );
  }
}
