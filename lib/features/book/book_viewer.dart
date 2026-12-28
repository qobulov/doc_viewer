import 'dart:async';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../../l10n/l10n.dart';
import '../../shared/kept_values.dart';
import '../file_manager/local_file.dart';
import '../viewer/viewer_message.dart';
import '../viewer/viewer_scaffold.dart';
import 'book.dart';

class BookViewer extends StatefulWidget {
  const BookViewer({super.key, required this.file, required this.onChapter});

  final LocalFile file;

  /// The chapter is kept like the page of a PDF.
  final ValueChanged<int> onChapter;

  @override
  State<BookViewer> createState() => _BookViewerState();
}

class _BookViewerState extends State<BookViewer> {
  /// Links in the book are resolved against it. Nothing is loaded from there:
  /// the app has no internet access.
  static const _address = 'https://book.invalid/';

  final _page = WebViewController();
  Book? _book;
  bool _hasFailed = false;
  int _chapter = 0;
  late int _textSize = KeptValues.instance.get<int>(_sizeKey) ?? 115;
  static const _sizeKey = 'bookTextSize';

  /// How far the chapter is scrolled, in the pixels of the page.
  double _place = 0;

  /// The place moves by itself while a page is loading.
  bool _isLoading = true;

  /// Null until the first chapter is shown.
  Brightness? _brightness;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    Book? book;
    try {
      book = await readBook(widget.file.path);
      // A book needs no scripts.
      await _page.setJavaScriptMode(JavaScriptMode.disabled);
      await _page.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: _onLink,
          onPageFinished: (_) => _onLoaded(),
        ),
      );
      await _page.setOnScrollPositionChange(_onScroll);
      await _zoom();
    } catch (_) {
      // Shown in place of the book.
    }
    if (!mounted) return;
    setState(() {
      _book = book;
      _hasFailed = book == null;
      if (book != null) {
        _chapter = (widget.file.page - 1).clamp(0, book.chapters.length - 1);
      }
    });
    if (book == null) return;
    _place = KeptValues.instance.placeIn(widget.file) ?? 0;
    _show();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isChanged = _brightness != null && _brightness != _themeBrightness;
    if (isChanged) _show();
  }

  Brightness get _themeBrightness => Theme.of(context).brightness;

  Future<void> _zoom() async {
    final platform = _page.platform;
    if (platform is AndroidWebViewController) {
      await platform.setTextZoom(_textSize);
    }
  }

  void _onScroll(ScrollPositionChange change) {
    if (_isLoading || !mounted) return;
    _place = change.y;
    KeptValues.instance.setPlace(widget.file, _place);
  }

  Future<void> _onLoaded() async {
    if (_place > 0) await _page.scrollTo(0, _place.round());
    // A link may have opened it at a note.
    if (_place == 0) _place = (await _page.getScrollPosition()).dy;
    _isLoading = false;
  }

  /// Shows the chapter at [_place], or at the part called [anchor].
  void _show({String anchor = ''}) {
    _isLoading = true;
    _brightness = _themeBrightness;
    final chapter = _book!.chapters[_chapter];
    final colors = Theme.of(context).colorScheme;
    String css(Color color) =>
        '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
    // Last, so that it is stronger than the styles of the book.
    final style =
        '<meta name="viewport" content="width=device-width">'
        '<style>html,body{background:${css(colors.surface)}!important;'
        'color:${css(colors.onSurface)}!important;'
        'line-height:1.6!important}'
        'body{max-width:42em;margin:0 auto!important;padding:16px 20px 48px'
        '!important;overflow-wrap:break-word}'
        ':focus{outline:none}'
        'body *{color:inherit!important;background:transparent!important;'
        'border-color:${css(colors.outline)}!important}'
        'a{color:${css(colors.primary)}!important}'
        'img,svg{max-width:100%;height:auto}</style>';
    unawaited(_page.setBackgroundColor(colors.surface));
    unawaited(
      _page.loadHtmlString(
        '${htmlAt(chapter.html, anchor)}$style',
        baseUrl: '$_address${Uri.encodeFull(chapter.path)}',
      ),
    );
  }

  NavigationDecision _onLink(NavigationRequest request) {
    final address = Uri.parse(request.url);
    if (!request.url.startsWith(_address)) {
      return request.url.startsWith('data:') || request.url.startsWith('about:')
          ? NavigationDecision.navigate
          : NavigationDecision.prevent;
    }
    final target = _book!.indexOf(
      Uri.decodeComponent(address.path).substring(1),
    );
    if (target == _chapter) return NavigationDecision.navigate;
    if (target >= 0) _goTo(target, anchor: address.fragment);
    return NavigationDecision.prevent;
  }

  void _goTo(int chapter, {String anchor = ''}) {
    setState(() => _chapter = chapter);
    widget.onChapter(chapter + 1);
    _place = 0;
    KeptValues.instance.setPlace(widget.file, 0);
    _show(anchor: Uri.decodeComponent(anchor));
  }

  Future<void> _resize(int step) async {
    final old = _textSize;
    final place = _place;
    setState(() => _textSize = (old + step).clamp(70, 250));
    KeptValues.instance.set(_sizeKey, _textSize);
    await _zoom();
    // The page is as much longer as its letters are larger.
    await Future<void>.delayed(const Duration(milliseconds: 150));
    if (mounted) await _page.scrollTo(0, (place * _textSize / old).round());
  }

  String _titleOf(int index) {
    final title = _book!.chapters[index].title;
    return title.isEmpty ? context.l10n.partNumber(index + 1) : title;
  }

  Future<void> _showContents() async {
    final chosen = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (context) => ListView.builder(
        itemCount: _book!.chapters.length,
        itemBuilder: (context, index) => ListTile(
          title: Text(_titleOf(index)),
          selected: index == _chapter,
          onTap: () => Navigator.pop(context, index),
        ),
      ),
    );
    if (chosen != null && mounted) _goTo(chosen);
  }

  @override
  Widget build(BuildContext context) {
    final book = _book;
    return ViewerScaffold(
      file: widget.file,
      actions: [
        if (book != null) ...[
          IconButton(
            tooltip: context.l10n.smallerText,
            onPressed: () => _resize(-15),
            icon: const Icon(Icons.text_decrease_rounded),
          ),
          IconButton(
            tooltip: context.l10n.largerText,
            onPressed: () => _resize(15),
            icon: const Icon(Icons.text_increase_rounded),
          ),
        ],
      ],
      bottomBar: book == null ? null : _chapterBar(book),
      body: _hasFailed
          ? ViewerMessage(
              title: context.l10n.cannotOpenBook,
              detail: context.l10n.bookMaybeProtected,
            )
          : book == null
          ? const Center(child: CircularProgressIndicator())
          : WebViewWidget(controller: _page),
    );
  }

  Widget _chapterBar(Book book) => BottomAppBar(
    height: 64,
    child: Row(
      children: [
        IconButton(
          tooltip: context.l10n.previousChapter,
          onPressed: _chapter == 0 ? null : () => _goTo(_chapter - 1),
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        Expanded(
          child: TextButton.icon(
            onPressed: _showContents,
            icon: const Icon(Icons.toc_rounded),
            label: Text(
              '${_titleOf(_chapter)} · ${_chapter + 1} / '
              '${book.chapters.length}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        IconButton(
          tooltip: context.l10n.nextChapter,
          onPressed: _chapter == book.chapters.length - 1
              ? null
              : () => _goTo(_chapter + 1),
          icon: const Icon(Icons.chevron_right_rounded),
        ),
      ],
    ),
  );
}
