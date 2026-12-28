import 'folder_entry.dart';
import 'local_file.dart';

/// The storage of the device and its memory cards, as far as the app may see it.
typedef DeviceFolders = ({
  List<FolderEntry> folders,

  /// The user can still allow it in the settings.
  bool canAsk,
});

class StoppedException implements Exception {}

/// Lets the user end long work.
class Stop {
  bool isAsked = false;

  void check() {
    if (isAsked) throw StoppedException();
  }
}

/// Folders on the device that the user has given access to.
abstract interface class FolderStore {
  Future<DeviceFolders> deviceFolders();

  /// Opens the settings of Android; there is no answer.
  Future<void> askForDevice();

  Future<List<FolderEntry>> savedFolders();

  /// Asks the user for a folder and remembers it; null when they cancel.
  Future<FolderEntry?> addFolder();

  /// Gives the access back. The folder itself is not touched.
  Future<void> forgetFolder(FolderEntry folder);

  Future<List<FolderEntry>> list(FolderEntry folder);

  Future<void> rename(FolderEntry entry, String newName);

  /// Deletes for good; Android has no trash for these files.
  Future<void> delete(FolderEntry entry);

  Future<void> newFolder(FolderEntry parent, String name);

  /// Copies into [destination]; when the name is taken the copy gets a new one.
  /// After an error or a [stop] nothing of the copy is left.
  Future<void> copy(FolderEntry entry, FolderEntry destination, Stop stop);

  /// Like [copy], but the original is gone after it.
  Future<void> move(FolderEntry entry, FolderEntry destination, Stop stop);

  /// A copy that the viewers can read, or the file itself when they only read.
  Future<LocalFile> openLocally(FolderEntry file);
}
