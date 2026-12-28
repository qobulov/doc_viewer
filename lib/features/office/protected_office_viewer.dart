import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../../l10n/l10n.dart';
import '../../shared/app_icons.dart';
import '../file_manager/local_file.dart';
import '../viewer/pdf_dialogs.dart';
import '../viewer/viewer_message.dart';
import '../viewer/viewer_scaffold.dart';
import 'protected_office.dart';

/// Asks for the password of a document that has one. The unlocked copy is
/// deleted when the user leaves it.
class ProtectedOfficeViewer extends StatefulWidget {
  const ProtectedOfficeViewer({
    super.key,
    required this.file,
    required this.show,
  });

  final LocalFile file;

  /// The path of the unlocked copy is null for a file without a password. A
  /// copy can only be read: saving or sharing it would drop the password.
  final Widget Function({String? unlocked}) show;

  @override
  State<ProtectedOfficeViewer> createState() => _ProtectedOfficeViewerState();
}

class _ProtectedOfficeViewerState extends State<ProtectedOfficeViewer> {
  bool? _isProtected;
  File? _unlocked;
  bool _isWaiting = false;
  bool _hasFailed = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  @override
  void dispose() {
    _unlocked?.delete().ignore();
    super.dispose();
  }

  Future<void> _check() async {
    var isProtected = false;
    try {
      isProtected = await isProtectedOffice(widget.file.path);
    } catch (_) {
      // The viewer tells that the file cannot be read.
    }
    if (!mounted) return;
    setState(() => _isProtected = isProtected);
    if (isProtected) await _ask();
  }

  static Future<File> _newTarget() async {
    final cache = await getTemporaryDirectory();
    final folder = await Directory('${cache.path}/unlocked').create();
    return File('${folder.path}/${DateTime.now().microsecondsSinceEpoch}');
  }

  Future<void> _ask() async {
    var isAgain = false;
    while (mounted) {
      final password = await askPassword(
        context,
        title: isAgain
            ? context.l10n.wrongPassword
            : context.l10n.documentProtected,
      );
      if (password == null || !mounted) return;
      setState(() => _isWaiting = true);
      final target = await _newTarget();
      var isOpen = false;
      try {
        isOpen = await unlockOffice(widget.file.path, target.path, password);
      } catch (_) {
        _hasFailed = true;
      }
      if (!mounted) {
        if (isOpen) await target.delete();
        return;
      }
      setState(() {
        _isWaiting = false;
        if (isOpen) _unlocked = target;
      });
      if (isOpen || _hasFailed) return;
      isAgain = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isProtected == false) return widget.show();
    if (_unlocked case final file?) {
      return widget.show(unlocked: file.path);
    }
    return ViewerScaffold(
      file: widget.file,
      body: _hasFailed
          ? ViewerMessage(
              title: context.l10n.cannotOpenFile,
              detail: context.l10n.officeUnknownProtection,
            )
          : _isProtected == null || _isWaiting
          ? const Center(child: CircularProgressIndicator.adaptive())
          : ViewerMessage(
              icon: AppIcons.lockOutline,
              title: context.l10n.documentProtected,
              action: FilledButton(
                onPressed: _ask,
                child: Text(context.l10n.enterPassword),
              ),
            ),
    );
  }
}
