import 'package:doc_viewer/features/file_manager/local_file.dart';
import 'package:doc_viewer/features/file_manager/recent_files.dart';

/// Keeps the list in memory: widget tests cannot wait for real files.
class FakeRecentFiles implements RecentFiles {
  FakeRecentFiles([List<LocalFile> files = const []]) : files = [...files];

  final List<LocalFile> files;

  @override
  Future<List<LocalFile>> all() async => [...files];

  @override
  Future<LocalFile> add(LocalFile file) async {
    files
      ..removeWhere(file.isSameDocument)
      ..insert(0, file);
    return file;
  }

  @override
  Future<void> remove(LocalFile file) async =>
      files.removeWhere(file.isSameDocument);

  @override
  Future<void> closed() async {}

  @override
  Future<void> clear() async => files.clear();

  @override
  Future<void> savePage(LocalFile file, int page) async {}
}
