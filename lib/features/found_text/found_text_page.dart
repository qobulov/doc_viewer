import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../../l10n/l10n.dart';
import '../../shared/app_icons.dart';
import '../../shared/platform.dart';
import '../../shared/panes.dart';
import '../../shared/save_files.dart';
import '../../shared/share_files.dart';
import '../editing/save_dialogs.dart';
import '../file_manager/local_file.dart';

/// Opens a page with [text]. [name] is the name of the document without its
/// ending.
Future<void> showFoundText(
  BuildContext context, {
  required String name,
  required String text,
  bool isUnsure = false,
}) => Navigator.push(
  context,
  MaterialPageRoute<void>(
    builder: (_) => FoundTextPage(name: name, text: text, isUnsure: isUnsure),
  ),
);

/// The text of a picture: can be corrected, copied, shared and saved.
class FoundTextPage extends StatefulWidget {
  const FoundTextPage({
    super.key,
    required this.name,
    required this.text,
    required this.isUnsure,
  });

  final String name;
  final String text;

  /// The user is asked to check it.
  final bool isUnsure;

  @override
  State<FoundTextPage> createState() => _FoundTextPageState();
}

class _FoundTextPageState extends State<FoundTextPage>
    implements LeavableViewer {
  static const _maxWidth = 720.0;

  late final _field = TextEditingController(text: widget.text);
  PanesState? _panes;

  /// What the user has last copied, shared or saved.
  late String _kept = widget.text;

  bool get _isChanged => _field.text != _kept;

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
    _field.dispose();
    super.dispose();
  }

  // --- Leaving ---

  @override
  bool get takesBack => true;

  @override
  Future<bool> leaveMode() async =>
      !_isChanged || await confirmDiscard(context);

  Future<void> _leave() async {
    if (!await leaveMode() || !mounted) return;
    setState(() => _kept = _field.text);
    await WidgetsBinding.instance.endOfFrame;
    if (mounted) Navigator.pop(context);
  }

  // --- Using the text ---

  Future<void> _copy() => _use(
    (text) => Clipboard.setData(ClipboardData(text: text)),
    done: (l10n) => l10n.textCopied,
    failed: (l10n) => l10n.notDone,
  );

  Future<void> _share() =>
      _use(shareText, failed: (l10n) => l10n.cannotShareFile);

  Future<void> _save() async {
    var isSaved = false;
    await _use((text) async {
      final directory = await getTemporaryDirectory();
      final file = File('${directory.path}/found_text.txt');
      await file.writeAsString(text);
      try {
        isSaved = await saveToPhone(
          LocalFile(
            name: '${widget.name}.txt',
            path: file.path,
            size: await file.length(),
          ),
        );
      } finally {
        await file.delete();
      }
    }, failed: (l10n) => l10n.cannotSaveChanges);
    if (isSaved) _say((l10n) => l10n.saved);
  }

  Future<void> _use(
    Future<void> Function(String text) action, {
    Localized? done,
    required Localized failed,
  }) async {
    final text = _field.text;
    try {
      await action(text);
    } catch (_) {
      return _say(failed);
    }
    if (!mounted) return;
    setState(() => _kept = text);
    if (done != null) _say(done);
  }

  void _say(Localized message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message(context.l10n))));
  }

  @override
  Widget build(BuildContext context) {
    final isTyping = MediaQuery.viewInsetsOf(context).bottom > 0;
    return ListenableBuilder(
      listenable: _field,
      builder: (context, body) => PopScope(
        canPop: !_isChanged,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _leave();
        },
        child: body!,
      ),
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 0,
          title: Text(context.l10n.foundText),
          actions: [
            // On iOS nothing floats over the text.
            if (isIos)
              IconButton(
                tooltip: context.l10n.copy,
                onPressed: _copy,
                icon: Icon(AppIcons.copy),
              ),
            IconButton(
              tooltip: context.l10n.share,
              onPressed: _share,
              icon: Icon(AppIcons.share),
            ),
            IconButton(
              tooltip: context.l10n.saveToPhone,
              onPressed: _save,
              icon: Icon(AppIcons.save),
            ),
          ],
        ),
        floatingActionButton: isTyping || isIos
            ? null
            : FloatingActionButton.extended(
                onPressed: _copy,
                icon: Icon(AppIcons.copy),
                label: Text(context.l10n.copy),
              ),
        body: Column(
          children: [
            if (widget.isUnsure) _Hint(text: context.l10n.unsureText),
            Expanded(child: _textField()),
          ],
        ),
      ),
    );
  }

  Widget _textField() => LayoutBuilder(
    builder: (context, constraints) {
      final double side = 16 + max(0, (constraints.maxWidth - _maxWidth) / 2);
      return TextField(
        controller: _field,
        expands: true,
        maxLines: null,
        autocorrect: false,
        textAlignVertical: TextAlignVertical.top,
        style: Theme.of(context).textTheme.bodyLarge,
        decoration: InputDecoration(
          border: InputBorder.none,
          // The last line can be scrolled above the button.
          contentPadding: EdgeInsets.fromLTRB(side, 16, side, 96),
        ),
      );
    },
  );
}

class _Hint extends StatelessWidget {
  const _Hint({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      color: colors.secondaryContainer,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Icon(AppIcons.infoOutline, color: colors.onSecondaryContainer),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: colors.onSecondaryContainer),
            ),
          ),
        ],
      ),
    );
  }
}
