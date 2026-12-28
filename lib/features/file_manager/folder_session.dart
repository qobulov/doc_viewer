import 'package:flutter/foundation.dart';

import '../viewer/text_lines.dart' show maxTextBytes;
import 'device_storage.dart';
import 'folder_entry.dart';
import 'folder_store.dart';
import 'local_file.dart';

/// What every open folder screen shares: how files are shown, and what is
/// waiting to be pasted.
class FolderSession extends ChangeNotifier {
  FolderSession({required this.store, required this.openFile}) {
    DeviceStorage.changes.addListener(_onChange);
  }

  void _onChange() {
    _changes++;
    notifyListeners();
  }

  @override
  void dispose() {
    DeviceStorage.changes.removeListener(_onChange);
    super.dispose();
  }

  final FolderStore store;
  final ValueChanged<LocalFile> openFile;

  /// A large file of an unknown type is not worth copying.
  Future<LocalFile> read(FolderEntry entry) async =>
      entry.category == FileCategory.other &&
          entry.size > maxTextBytes &&
          !DeviceStorage.holds(entry)
      ? LocalFile(name: entry.name, path: '', size: entry.size, uri: entry.uri)
      : store.openLocally(entry);

  SortField get sortField => _sortField;
  SortField _sortField = SortField.name;

  bool get descending => _descending;
  bool _descending = false;

  bool get isGrid => _isGrid;
  bool _isGrid = false;

  /// Waits to be pasted.
  List<FolderEntry> get toCopy => _toCopy;
  List<FolderEntry> _toCopy = const [];

  /// The originals go away when they are pasted.
  bool get isMove => _isMove;
  bool _isMove = false;

  /// What is running now, for example "Copying 2 of 5"; null when idle. It goes
  /// on when the user leaves the folder.
  String? get progress => _progress;
  String? _progress;
  Stop? _stop;

  /// Null when it cannot be stopped or has been already.
  VoidCallback? get stop => _stop == null || _stop!.isAsked
      ? null
      : () {
          _stop!.isAsked = true;
          notifyListeners();
        };

  /// Grows when files were changed, so that open folders read them again.
  int get changes => _changes;
  int _changes = 0;

  /// Picking the current field again turns the order around.
  void sortBy(SortField field) {
    _descending = field == _sortField && !_descending;
    _sortField = field;
    notifyListeners();
  }

  void toggleGrid() {
    _isGrid = !_isGrid;
    notifyListeners();
  }

  void setToCopy(List<FolderEntry> entries, {bool isMove = false}) {
    _toCopy = entries;
    _isMove = isMove;
    notifyListeners();
  }

  /// Runs [action] for each entry, goes on after a failure and returns the names
  /// of those that failed. After a stop the rest is left as it is.
  Future<List<String>> run(
    List<FolderEntry> entries, {
    required String Function(int number, int count) progress,
    required Future<void> Function(FolderEntry entry, Stop stop) action,
    bool canStop = false,
  }) async {
    final failed = <String>[];
    final stop = Stop();
    _stop = canStop ? stop : null;
    for (final (index, entry) in entries.indexed) {
      if (stop.isAsked) break;
      _progress = progress(index + 1, entries.length);
      notifyListeners();
      try {
        await action(entry, stop);
      } on StoppedException {
        break;
      } catch (_) {
        failed.add(entry.name);
      }
    }
    _progress = null;
    _stop = null;
    _changes++;
    notifyListeners();
    return failed;
  }
}
