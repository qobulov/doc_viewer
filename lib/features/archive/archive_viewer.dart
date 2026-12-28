import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../../l10n/l10n.dart';
import '../../shared/app_icons.dart';
import '../../shared/platform.dart';
import '../file_manager/device_storage.dart';
import '../file_manager/entry_views.dart';
import '../file_manager/folder_entry.dart';
import '../file_manager/local_file.dart';
import '../settings/app_info.dart';
import '../viewer/pdf_dialogs.dart';
import '../viewer/viewer_message.dart';
import '../viewer/viewer_scaffold.dart';
import 'archive_files.dart';

/// An archive as a folder: a tap opens a folder or unpacks and shows one file.
class ArchiveViewer extends StatefulWidget {
  const ArchiveViewer({super.key, required this.file, required this.openFile});

  final LocalFile file;
  final void Function(BuildContext context, LocalFile file) openFile;

  @override
  State<ArchiveViewer> createState() => _ArchiveViewerState();
}

class _ArchiveViewerState extends State<ArchiveViewer> {
  ArchiveTree? _tree;
  bool _hasFailed = false;
  bool _isNotSupported = false;

  /// The names of the files are protected and the user gave no password.
  bool _isLocked = false;
  String _folder = '';
  bool _isUnpacking = false;

  /// The one that worked last; an archive mostly has one for all files.
  String? _password;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    String? password;
    while (true) {
      try {
        final entries = await ArchiveFiles.list(
          widget.file.path,
          password: password,
        );
        if (!mounted) return;
        setState(() {
          _tree = ArchiveTree([
            for (final entry in entries)
              entry.path.isEmpty ? _named(entry) : entry,
          ]);
          _password = password;
        });
        return;
      } on ArchivePasswordException {
        if (!mounted) return;
        password = await askPassword(
          context,
          title: password == null
              ? context.l10n.archiveProtected
              : context.l10n.wrongPassword,
        );
        if (password != null) continue;
        if (mounted) setState(() => _isLocked = true);
        return;
      } on ArchiveNotSupportedException {
        if (mounted) setState(() => _isNotSupported = true);
        return;
      } catch (_) {
        if (mounted) setState(() => _hasFailed = true);
        return;
      }
    }
  }

  /// "notes.txt.gz" has one file without a name: "notes.txt".
  ArchiveEntry _named(ArchiveEntry entry) {
    final name = widget.file.name;
    final dot = name.lastIndexOf('.');
    return (
      index: entry.index,
      path: dot > 0 ? name.substring(0, dot) : name,
      isFolder: entry.isFolder,
      size: entry.size,
      modified: entry.modified,
      isLocked: entry.isLocked,
      isProtected: entry.isProtected,
    );
  }

  void _goUp() {
    final slash = _folder.lastIndexOf('/');
    setState(() => _folder = slash < 0 ? '' : _folder.substring(0, slash));
  }

  Future<void> _onTap(FolderEntry entry) async {
    if (_isUnpacking) return;
    if (entry.isFolder) {
      setState(() => _folder = entry.uri);
      return;
    }
    setState(() => _isUnpacking = true);
    final file = await _unpack(_tree!.file(entry));
    if (!mounted) return;
    setState(() => _isUnpacking = false);
    if (file != null) widget.openFile(context, file);
  }

  /// Null when it is not possible or the user gives up.
  Future<LocalFile?> _unpack(ArchiveEntry entry) async {
    if (!ArchiveFiles.canUnpack(entry)) {
      _say((l10n) => l10n.protectedNotYet);
      return null;
    }
    LocalFile? file;
    try {
      await _withPassword(needsPassword: entry.isLocked, (password) async {
        file = await ArchiveFiles.unpack(
          widget.file.path,
          entry,
          password: password,
        );
      });
    } catch (_) {
      _say((l10n) => l10n.cannotUnpack);
    }
    return file;
  }

  /// Runs [work], again and again until the password is right; false when the
  /// user gives up.
  Future<bool> _withPassword(
    Future<void> Function(String? password) work, {
    required bool needsPassword,
  }) async {
    var password = _password;
    var isAgain = false;
    while (true) {
      if (needsPassword && password == null) {
        if (!mounted) return false;
        password = await askPassword(
          context,
          title: isAgain
              ? context.l10n.wrongPassword
              : context.l10n.fileProtected,
        );
        if (password == null) return false;
      }
      try {
        await work(password);
        _password = password;
        return true;
      } on ArchivePasswordException {
        password = null;
        isAgain = true;
        needsPassword = true;
      }
    }
  }

  /// Only with the access to the storage is there a place for the files.
  late final Future<bool> _canUnpackAll = () async {
    if (isIos) return true;
    try {
      return await const DeviceStorage().isAllowed() ?? false;
    } catch (_) {
      return false;
    }
  }();

  /// Next to the archive. One from another app goes to Download; on iOS to the
  /// folder of this app in Files.
  Future<void> _unpackAll() async {
    if (!_tree!.canUnpackAll) return _say((l10n) => l10n.protectedNotYet);
    final own = isIos ? await getApplicationDocumentsDirectory() : null;
    if (!mounted) return;
    final uri = widget.file.uri;
    final parent = uri != null && uri.startsWith('file:')
        ? File(Uri.parse(uri).toFilePath()).parent
        : own ?? Directory(DeviceStorage.downloads);
    // Files shows it under the name of the app.
    final shown = parent.path == own?.path
        ? appName
        : parent.path.split('/').last;
    setState(() => _isUnpacking = true);
    try {
      final taken = parent.list().map((e) => e.path.split('/').last);
      final name = freeName(
        widget.file.baseName,
        await taken.toList(),
        isFolder: true,
      );
      final isDone = await _withPassword(
        needsPassword: _tree!.hasLocked,
        (password) => ArchiveFiles.unpackAll(
          widget.file.path,
          folder: '${parent.path}/$name',
          onlyName: widget.file.baseName,
          password: password,
        ),
      );
      if (!isDone) return;
      DeviceStorage.changes.value++;
      _say((l10n) => l10n.unpackedTo('$shown/$name'));
    } catch (_) {
      _say((l10n) => l10n.cannotUnpack);
    } finally {
      if (mounted) setState(() => _isUnpacking = false);
    }
  }

  void _say(Localized message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message(context.l10n))));
  }

  @override
  Widget build(BuildContext context) {
    final count = _tree?.fileCount;
    return PopScope(
      canPop: _folder.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goUp();
      },
      child: ViewerScaffold(
        hasFullScreen: false,
        file: widget.file,
        actions: [
          if (count != null && count > 0)
            FutureBuilder(
              future: _canUnpackAll,
              builder: (context, state) => state.data != true
                  ? const SizedBox.shrink()
                  : IconButton(
                      tooltip: context.l10n.unpackAll,
                      onPressed: _isUnpacking ? null : _unpackAll,
                      icon: Icon(AppIcons.unarchive),
                    ),
            ),
        ],
        subtitle: count == null
            ? null
            : Text(
                _folder.isNotEmpty ? _folder : context.l10n.fileCount(count),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
        body: _body(),
      ),
    );
  }

  Widget _body() {
    if (_hasFailed) {
      return ViewerMessage(
        title: context.l10n.cannotOpenArchive,
        detail: context.l10n.maybeDamaged,
      );
    }
    if (_isNotSupported) {
      return ViewerMessage(
        icon: AppIcons.lockOutline,
        title: context.l10n.protectedNotYet,
        detail: context.l10n.protectedNotYetDetail,
      );
    }
    if (_isLocked) {
      return ViewerMessage(
        icon: AppIcons.lockOutline,
        title: context.l10n.archiveProtected,
        action: FilledButton(
          onPressed: () {
            setState(() => _isLocked = false);
            _load();
          },
          child: Text(context.l10n.enterPassword),
        ),
      );
    }
    final tree = _tree;
    if (tree == null) {
      return const Center(child: CircularProgressIndicator.adaptive());
    }
    if (tree.fileCount == 0) {
      return ViewerMessage(
        icon: AppIcons.folderOpen,
        title: context.l10n.archiveEmpty,
      );
    }
    return Column(
      children: [
        if (_isUnpacking) const LinearProgressIndicator(),
        Expanded(
          child: EntryCollection(
            // Each folder begins at its top.
            key: ValueKey(_folder),
            entries: tree.entriesOf(_folder),
            isGrid: false,
            selected: const {},
            onTap: _onTap,
            onLongPress: _onTap,
          ),
        ),
      ],
    );
  }
}
