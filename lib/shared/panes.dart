import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../features/viewer/viewer_message.dart';
import '../l10n/l10n.dart';
import 'app_icons.dart';

/// The files and the open document. On a wide screen they stand side by side,
/// on a narrow one the document covers the files. Both have a navigator of
/// their own, so turning the device keeps what is open in them.
class Panes extends StatefulWidget {
  const Panes({super.key, required this.files});

  final Widget files;

  static PanesScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PanesScope>();

  static PanesState of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<PanesScope>()!.state;

  @override
  State<Panes> createState() => PanesState();
}

/// A viewer that may have changes the user has not saved.
abstract interface class LeavableViewer {
  /// Ends searching or editing; false when the user wants to stay.
  Future<bool> leaveMode();

  /// Going back ends a mode or closes a sheet of the viewer first.
  bool get takesBack;
}

class PanesState extends State<Panes> {
  static const _minWidth = 840.0;
  static const _filesWidth = 380.0;

  final _files = GlobalKey<NavigatorState>();
  final _document = GlobalKey<NavigatorState>();
  final _viewers = <LeavableViewer>[];

  /// Null when no document is open.
  _DocumentRoute? _open;
  String? _openUri;
  bool _isInFolder = false;
  bool _isFull = false;
  bool _isWide = false;

  bool get _isSplit => _isWide && !_isFull && (_open != null || _isInFolder);

  /// Nothing of the files can be seen; not yet while the page slides in.
  bool get _isCovered => !_isSplit && (_open?.animation?.isCompleted ?? false);

  void addViewer(LeavableViewer viewer) => _viewers.add(viewer);

  void removeViewer(LeavableViewer viewer) {
    _viewers.remove(viewer);
    // Not now: the widgets are being taken down.
    if (_isFull) {
      WidgetsBinding.instance.addPostFrameCallback((_) => setFull(false));
    }
  }

  /// Whether another document may take the place of the open one.
  Future<bool> canLeave() async =>
      _viewers.isEmpty || await _viewers.last.leaveMode();

  /// Shows [viewer] in place of the open document. Completes with true when the
  /// user closes it and with false when another one takes its place.
  Future<bool> open(Widget viewer, {String? uri}) async {
    final route = _DocumentRoute(
      isInstant: _isWide && !_isFull,
      builder: (_) => viewer,
    );
    final navigator = _document.currentState!;
    final closed = _open == null
        ? navigator.push(route)
        : navigator.pushAndRemoveUntil(route, (other) => other.isFirst);
    setState(() {
      _open = route;
      _openUri = uri;
    });
    route.animation!.addStatusListener((_) {
      if (mounted) setState(() {});
    });
    await closed;
    if (!mounted || _open != route) return false;
    setState(() {
      _open = null;
      _openUri = null;
    });
    setFull(false);
    return true;
  }

  /// Closes the open document when its file is going to change its place; false
  /// when the user wants to stay in it.
  Future<bool> closeIf(bool Function(String uri) isAffected) async {
    final uri = _openUri;
    if (_open == null || uri == null || !isAffected(uri)) return true;
    if (!await canLeave() || !mounted) return false;
    _document.currentState!.popUntil((route) => route.isFirst);
    return true;
  }

  /// Full screen: the document alone, without the files and the bars of Android.
  void setFull(bool isFull) {
    if (!mounted || isFull == _isFull) return;
    setState(() => _isFull = isFull);
    unawaited(
      SystemChrome.setEnabledSystemUIMode(
        isFull ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
      ),
    );
  }

  void _goBack() {
    if (_isFull && _viewers.isNotEmpty && !_viewers.last.takesBack) {
      return setFull(false);
    }
    (_open == null ? _files : _document).currentState!.maybePop();
  }

  bool _onFilesChange(NavigationNotification change) {
    if (change.canHandlePop != _isInFolder) {
      setState(() => _isInFolder = change.canHandlePop);
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _open == null && !_isInFolder,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _goBack();
    },
    child: LayoutBuilder(
      builder: (context, constraints) {
        _isWide = constraints.maxWidth >= _minWidth;
        return PanesScope(
          state: this,
          isWide: _isWide,
          isSplit: _isSplit,
          isFull: _isFull,
          openUri: _openUri,
          child: _panes(context, constraints.maxWidth),
        );
      },
    ),
  );

  /// The same widgets in every layout, so that none loses its state.
  Widget _panes(BuildContext context, double width) {
    final isUnused = _open == null && !_isSplit;
    return Stack(
      children: [
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          width: _isSplit ? _filesWidth : width,
          child: Offstage(
            offstage: _isCovered,
            child: MediaQuery.removePadding(
              context: context,
              removeRight: _isSplit,
              child: ScaffoldMessenger(
                child: NotificationListener<NavigationNotification>(
                  onNotification: _onFilesChange,
                  child: Navigator(
                    key: _files,
                    onGenerateRoute: (_) =>
                        MaterialPageRoute<void>(builder: (_) => widget.files),
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: _isSplit ? _filesWidth : 0,
          top: 0,
          bottom: 0,
          right: 0,
          child: IgnorePointer(
            ignoring: isUnused,
            child: ExcludeSemantics(
              excluding: isUnused,
              // Keeps the pages inside from hiding the files from a reader.
              child: Semantics(
                container: true,
                explicitChildNodes: true,
                child: MediaQuery.removePadding(
                  context: context,
                  removeLeft: _isSplit,
                  child: ScaffoldMessenger(
                    child: NotificationListener<NavigationNotification>(
                      onNotification: (_) => true,
                      child: Navigator(
                        key: _document,
                        onGenerateRoute: (_) => PageRouteBuilder<void>(
                          opaque: false,
                          pageBuilder: (_, _, _) => const _NoDocument(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (_isSplit)
          const Positioned(
            left: _filesWidth,
            top: 0,
            bottom: 0,
            child: VerticalDivider(width: 1),
          ),
      ],
    );
  }
}

class PanesScope extends InheritedWidget {
  const PanesScope({
    super.key,
    required this.state,
    required this.isWide,
    required this.isSplit,
    required this.isFull,
    required this.openUri,
    required super.child,
  });

  final PanesState state;
  final bool isWide;
  final bool isSplit;

  /// The document takes the whole screen.
  final bool isFull;

  /// The open file, when it is from a folder.
  final String? openUri;

  @override
  bool updateShouldNotify(PanesScope old) =>
      isWide != old.isWide ||
      isSplit != old.isSplit ||
      isFull != old.isFull ||
      openUri != old.openUri;
}

/// The page that stands beside the files; pages over it, such as a file from an
/// archive, are usual ones.
class _DocumentRoute extends MaterialPageRoute<void> {
  _DocumentRoute({required super.builder, required this.isInstant});

  /// Beside the files a new document only takes the place of the old one.
  final bool isInstant;

  @override
  Duration get transitionDuration =>
      isInstant ? Duration.zero : super.transitionDuration;

  @override
  Duration get reverseTransitionDuration =>
      isInstant ? Duration.zero : super.reverseTransitionDuration;
}

/// Whether the viewer around [context] is the first over the files.
bool isFirstDocument(BuildContext context) =>
    ModalRoute.of(context) is _DocumentRoute;

class _NoDocument extends StatelessWidget {
  const _NoDocument();

  @override
  Widget build(BuildContext context) =>
      !(Panes.maybeOf(context)?.isSplit ?? false)
      ? const SizedBox.shrink()
      : Scaffold(
          body: ViewerMessage(
            icon: AppIcons.tapFile,
            title: context.l10n.tapFileHint,
          ),
        );
}
