import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../shared/page_taps.dart';
import '../../shared/panes.dart';
import '../../shared/share_files.dart';
import '../file_manager/favorites.dart';
import '../file_manager/local_file.dart';

/// The frame around each viewer: name, share button and the viewer's actions.
class ViewerScaffold extends StatefulWidget {
  const ViewerScaffold({
    super.key,
    required this.file,
    required this.body,
    this.subtitle,
    this.onTitleTap,
    this.actions = const [],
    this.modeBar,
    this.onCloseMode,
    this.bottomBar,
    this.hasFullScreen = true,
  });

  final LocalFile file;
  final Widget body;
  final Widget? subtitle;
  final VoidCallback? onTitleTap;
  final List<Widget> actions;

  /// Shown in place of the app bar, for example to search; back closes it first.
  final PreferredSizeWidget? modeBar;

  /// Completes when the mode is over or the user has decided to stay in it.
  final FutureOr<void> Function()? onCloseMode;
  final Widget? bottomBar;

  /// False for lists, which are not read.
  final bool hasFullScreen;

  @override
  State<ViewerScaffold> createState() => _ViewerScaffoldState();
}

class _ViewerScaffoldState extends State<ViewerScaffold>
    implements LeavableViewer {
  PanesState? _panes;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_panes != null) return;
    _panes = Panes.maybeOf(context)?.state;
    _panes?.addViewer(this);
  }

  @override
  void dispose() {
    _panes?.removeViewer(this);
    super.dispose();
  }

  @override
  Future<bool> leaveMode() async {
    if (widget.modeBar == null) return true;
    await widget.onCloseMode?.call();
    await WidgetsBinding.instance.endOfFrame;
    return !mounted || widget.modeBar == null;
  }

  @override
  bool get takesBack =>
      widget.modeBar != null || !(ModalRoute.of(context)?.isCurrent ?? true);

  Future<void> _share(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    try {
      await shareFiles([widget.file]);
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.cannotShareFile)));
    }
  }

  // --- Full screen ---

  /// Told once each time the app runs.
  static bool _isTold = false;

  /// The bars lie over the page for a while.
  bool _areBarsShown = false;

  void _enterFull() {
    _areBarsShown = false;
    _panes!.setFull(true);
    if (_isTold) return;
    _isTold = true;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(context.l10n.tapPageHint),
        duration: Duration(seconds: 2),
      ),
    );
  }

  void _showBars(bool areShown) {
    if (areShown != _areBarsShown) setState(() => _areBarsShown = areShown);
  }

  /// A bar over the page: the page does not move when it comes and goes.
  Widget _overlay(Widget bar, {required bool isTop}) => Align(
    alignment: isTop ? Alignment.topCenter : Alignment.bottomCenter,
    child: IgnorePointer(
      ignoring: !_areBarsShown,
      child: ExcludeSemantics(
        excluding: !_areBarsShown,
        child: AnimatedSlide(
          offset: _areBarsShown ? Offset.zero : Offset(0, isTop ? -1.1 : 1.1),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          child: Material(elevation: 3, child: bar),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final isFull = Panes.maybeOf(context)?.isFull ?? false;
    // Editing and searching need their bars all the time.
    final hidesBars = isFull && widget.modeBar == null;
    return PopScope(
      canPop: widget.modeBar == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) widget.onCloseMode?.call();
      },
      child: Scaffold(
        appBar: hidesBars ? null : widget.modeBar ?? _fileBar(context),
        bottomNavigationBar: hidesBars ? null : widget.bottomBar,
        body: ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              PageTaps(
                isEnabled: hidesBars,
                onTap: () => _showBars(!_areBarsShown),
                onDrag: () => _showBars(false),
                child: widget.body,
              ),
              if (hidesBars) ...[
                _overlay(
                  SafeArea(
                    bottom: false,
                    child: SizedBox(
                      height: kToolbarHeight,
                      child: _fileBar(context),
                    ),
                  ),
                  isTop: true,
                ),
                if (widget.bottomBar case final bar?)
                  _overlay(bar, isTop: false),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Null for the usual arrow, for example back to the folder in an archive.
  Widget? _closeButton(BuildContext context) =>
      (Panes.maybeOf(context)?.isSplit ?? false) &&
          isFirstDocument(context) &&
          ModalRoute.of(context)?.popDisposition != RoutePopDisposition.doNotPop
      ? IconButton(
          tooltip: context.l10n.close,
          onPressed: () => Navigator.maybePop(context),
          icon: const Icon(Icons.close_rounded),
        )
      : null;

  AppBar _fileBar(BuildContext context) => AppBar(
    leading: _closeButton(context),
    titleSpacing: 0,
    title: InkWell(
      onTap: widget.onTitleTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: 48,
          minWidth: double.infinity,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.file.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            ?widget.subtitle,
          ],
        ),
      ),
    ),
    actions: [
      ...widget.actions,
      if (widget.hasFullScreen) ?_fullButton(context),
      ..._fileActions(context),
    ],
  );

  Widget? _fullButton(BuildContext context) {
    final panes = Panes.maybeOf(context);
    if (panes == null) return null;
    return IconButton(
      tooltip: panes.isFull
          ? context.l10n.leaveFullScreen
          : context.l10n.fullScreen,
      onPressed: panes.isFull ? () => panes.state.setFull(false) : _enterFull,
      icon: Icon(
        panes.isFull ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
      ),
    );
  }

  /// What can be done with any file; in a menu where the bar is short.
  List<Widget> _fileActions(BuildContext context) {
    final file = widget.file;
    final favorites = Favorites.canHold(file)
        ? FavoritesScope.maybeOf(context)
        : null;
    final isFavorite = favorites?.entryOf(file) != null;
    final label = favoriteLabel(context.l10n, isFavorite: isFavorite);
    if (file.path.isEmpty && favorites == null) return const [];
    if (MediaQuery.sizeOf(context).width < 600) {
      return [
        PopupMenuButton<void>(
          tooltip: context.l10n.more,
          itemBuilder: (_) => [
            if (favorites != null)
              PopupMenuItem(
                onTap: () => toggleFavorite(context, file),
                child: Text(label),
              ),
            if (file.path.isNotEmpty)
              PopupMenuItem(
                onTap: () => _share(context),
                child: Text(context.l10n.share),
              ),
          ],
        ),
      ];
    }
    return [
      if (favorites != null)
        IconButton(
          tooltip: label,
          onPressed: () => toggleFavorite(context, file),
          icon: isFavorite
              ? const Icon(Icons.star_rounded, color: favoriteColor)
              : const Icon(Icons.star_border_rounded),
        ),
      if (file.path.isNotEmpty)
        IconButton(
          tooltip: context.l10n.share,
          onPressed: () => _share(context),
          icon: const Icon(Icons.share_rounded),
        ),
    ];
  }
}
