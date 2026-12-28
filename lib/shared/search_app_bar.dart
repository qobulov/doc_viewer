import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import 'adaptive.dart';
import 'app_icons.dart';
import 'platform.dart';

/// Takes the place of the app bar while searching.
class SearchAppBar extends StatefulWidget implements PreferredSizeWidget {
  const SearchAppBar({
    super.key,
    required this.status,
    required this.onChanged,
    required this.onClose,
    this.initialText = '',
    this.onPrevious,
    this.onNext,
  });

  final String initialText;

  /// The result, for example "3 / 12".
  final String status;

  /// Called when the user stops typing, so a long search does not start for
  /// each letter.
  final ValueChanged<String> onChanged;
  final VoidCallback onClose;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Size get preferredSize => Size.fromHeight(barHeight);

  @override
  State<SearchAppBar> createState() => _SearchAppBarState();
}

class _SearchAppBarState extends State<SearchAppBar> {
  late final _text = TextEditingController(text: widget.initialText);
  Timer? _typing;

  @override
  void dispose() {
    _typing?.cancel();
    _text.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _typing?.cancel();
    _typing = Timer(
      const Duration(milliseconds: 300),
      () => widget.onChanged(text.trim()),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (isIos) return _iosBar();
    return AppBar(
      leading: IconButton(
        tooltip: context.l10n.closeSearch,
        onPressed: widget.onClose,
        icon: Icon(AppIcons.arrowBack),
      ),
      titleSpacing: 0,
      title: TextField(
        controller: _text,
        autofocus: widget.initialText.isEmpty,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: context.l10n.search,
          border: InputBorder.none,
        ),
        onChanged: _onChanged,
      ),
      actions: _results,
    );
  }

  /// The field in a capsule with the word to leave beside it.
  Widget _iosBar() => AppBar(
    automaticallyImplyLeading: false,
    titleSpacing: 16,
    title: CupertinoSearchTextField(
      controller: _text,
      autofocus: widget.initialText.isEmpty,
      placeholder: context.l10n.search,
      style: Theme.of(context).textTheme.bodyLarge,
      onChanged: _onChanged,
    ),
    actions: [
      ..._results,
      TextButton(
        onPressed: widget.onClose,
        child: Text(
          context.l10n.cancel,
          semanticsLabel: context.l10n.closeSearch,
          style: const TextStyle(fontWeight: FontWeight.w400),
        ),
      ),
    ],
  );

  List<Widget> get _results => [
    Text(widget.status),
    const SizedBox(width: 8),
    if (widget.onPrevious != null)
      IconButton(
        tooltip: context.l10n.previousMatch,
        onPressed: widget.onPrevious,
        icon: Icon(AppIcons.keyboardArrowUp),
      ),
    if (widget.onNext != null)
      IconButton(
        tooltip: context.l10n.nextMatch,
        onPressed: widget.onNext,
        icon: Icon(AppIcons.keyboardArrowDown),
      ),
  ];
}
