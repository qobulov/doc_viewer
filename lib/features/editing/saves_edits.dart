import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../shared/save_files.dart';
import '../../shared/share_files.dart';
import '../file_manager/local_file.dart';
import '../file_manager/recent_files.dart';
import 'edited_copy.dart';
import 'save_dialogs.dart';

/// What every viewer that can change its document does when the user saves.
mixin SavesEdits<T extends StatefulWidget> on State<T> {
  bool isSaving = false;

  /// Asks where to save and calls [onSaved] with the new document as soon as it
  /// is written. After an error the changes are still there.
  Future<void> saveEdits({
    required LocalFile file,
    required RecentFiles recent,
    required Future<void> Function(String target) write,
    required ValueChanged<LocalFile> onSaved,
    bool canReplace = true,
  }) async {
    final modified = canReplace ? await _modifiedNow(file) : null;
    if (!mounted) return;
    final choice = await askWhereToSave(context, canReplace: modified != null);
    if (choice == null || !mounted) return;
    if (choice == SaveChoice.replace &&
        isOtherTime(modified!, file.modified) &&
        !await confirmReplaceNewer(context)) {
      return;
    }
    if (!mounted) return;
    setState(() => isSaving = true);
    try {
      final saved = await saveEdited(
        file: file,
        write: write,
        recent: recent,
        choice: choice,
      );
      if (!mounted) return;
      onSaved(saved);
      await _deliver(saved, choice);
    } on NotReplacedException {
      showMessage((l10n) => l10n.notReplaced);
    } catch (_) {
      showMessage((l10n) => l10n.cannotSaveChanges);
    } finally {
      if (mounted) setState(() => isSaving = false);
    }
  }

  /// Null when there is no original, or it was moved or deleted.
  Future<int?> _modifiedNow(LocalFile file) async {
    try {
      return file.uri == null ? null : await modifiedOf(file.uri!);
    } catch (_) {
      return null;
    }
  }

  Future<void> _deliver(LocalFile saved, SaveChoice choice) async {
    switch (choice) {
      case SaveChoice.share:
        await shareFiles([saved]);
      case SaveChoice.toPhone:
        final isSaved = await saveToPhone(saved);
        showMessage((l10n) => isSaved ? l10n.saved : l10n.copyInRecent);
      case SaveChoice.replace:
        showMessage((l10n) => l10n.originalReplaced);
    }
  }

  void showMessage(Localized message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message(context.l10n))));
  }
}
