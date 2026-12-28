import '../../l10n/l10n.dart';
import 'local_file.dart';

/// A file or folder inside a folder the user has given access to.
class FolderEntry {
  const FolderEntry({
    required this.uri,
    required this.name,
    required this.isFolder,
    this.size = 0,
    this.modified = 0,
  });

  final String uri;
  final String name;
  final bool isFolder;
  final int size;

  /// Milliseconds since epoch, 0 when unknown.
  final int modified;

  String get extension => isFolder ? '' : extensionOf(name);

  String get kindAndSize =>
      LocalFile(name: name, path: '', size: size).kindAndSize;

  FileCategory get category =>
      isFolder ? FileCategory.other : FileCategory.of(name);
}

enum SortField {
  name,
  date,
  size,
  type;

  String labelIn(AppLocalizations l10n) => switch (this) {
    name => l10n.sortName,
    date => l10n.sortDate,
    size => l10n.sortSize,
    type => l10n.sortType,
  };
}

/// Folders first; entries that are equal in [field] are in name order.
List<FolderEntry> sortEntries(
  List<FolderEntry> entries,
  SortField field, {
  bool descending = false,
}) {
  // Made once for each entry: a sort compares each name many times.
  final names = {for (final entry in entries) entry: entry.name.toLowerCase()};
  int byName(FolderEntry a, FolderEntry b) =>
      compareNames(names[a]!, names[b]!);
  int compare(FolderEntry a, FolderEntry b) {
    if (a.isFolder != b.isFolder) return a.isFolder ? -1 : 1;
    final order = switch (field) {
      SortField.name => byName(a, b),
      SortField.date => a.modified.compareTo(b.modified),
      SortField.size => a.size.compareTo(b.size),
      SortField.type => a.extension.compareTo(b.extension),
    };
    if (order == 0) return byName(a, b);
    return descending ? -order : order;
  }

  return [...entries]..sort(compare);
}

/// Numbers inside names are compared as numbers: "file 2" is before "file 10".
int compareNames(String a, String b) {
  var i = 0, j = 0;
  while (i < a.length && j < b.length) {
    final endA = _digitsEnd(a, i), endB = _digitsEnd(b, j);
    if (endA > i && endB > j) {
      final numberA = a.substring(i, endA).replaceFirst(_leadingZeros, '');
      final numberB = b.substring(j, endB).replaceFirst(_leadingZeros, '');
      final byLength = numberA.length.compareTo(numberB.length);
      final order = byLength != 0 ? byLength : numberA.compareTo(numberB);
      if (order != 0) return order;
      i = endA;
      j = endB;
    } else {
      final order = a.codeUnitAt(i++).compareTo(b.codeUnitAt(j++));
      if (order != 0) return order;
    }
  }
  final byRest = (a.length - i).compareTo(b.length - j);
  return byRest != 0 ? byRest : a.compareTo(b);
}

final _leadingZeros = RegExp('^0+');

int _digitsEnd(String text, int start) {
  var end = start;
  while (end < text.length && text.codeUnitAt(end) ^ 0x30 <= 9) {
    end++;
  }
  return end;
}

/// [name], or "name (1)", "name (2)" … when it is in [taken]. Android's shared
/// storage ignores letter case, so this does too.
String freeName(String name, Iterable<String> taken, {required bool isFolder}) {
  final used = {for (final other in taken) other.toLowerCase()};
  if (!used.contains(name.toLowerCase())) return name;
  final dot = isFolder ? -1 : name.lastIndexOf('.');
  final base = dot <= 0 ? name : name.substring(0, dot);
  final ending = dot <= 0 ? '' : name.substring(dot);
  var number = 1;
  while (used.contains('$base ($number)$ending'.toLowerCase())) {
    number++;
  }
  return '$base ($number)$ending';
}

/// Why [name] cannot be used next to [siblings]; null when it can.
Localized? nameProblem(String name, Iterable<String> siblings) {
  if (name.isEmpty) return (l10n) => l10n.enterName;
  if (name == '.' || name == '..' || name.contains(RegExp(r'[/\\:*?"<>|]'))) {
    return (l10n) => l10n.nameHasBadSigns;
  }
  final taken = siblings.any((s) => s.toLowerCase() == name.toLowerCase());
  return taken ? (l10n) => l10n.nameTaken : null;
}

/// True when [folderUri] is [entryUri] itself or lies inside it, also when one
/// of them is known by its path and the other through Android's picker.
bool isInside(String folderUri, String entryUri) {
  final folder = _placeOf(folderUri);
  final entry = _placeOf(entryUri);
  return folder == entry || folder.startsWith('$entry/');
}

/// The path without "/" at the end. The last part of a document URI is its id,
/// for example "primary:Books/Old", which has a path only in the storage of the
/// device.
String _placeOf(String uri) {
  final parsed = Uri.parse(uri);
  var place = parsed.path;
  if (parsed.scheme == 'file') {
    place = parsed.toFilePath(windows: false);
  } else {
    final id = parsed.pathSegments.lastOrNull ?? '';
    final colon = id.indexOf(':');
    if (parsed.host != 'com.android.externalstorage.documents' || colon < 0) {
      return id;
    }
    final volume = id.substring(0, colon);
    final root = volume == 'primary' ? 'emulated/0' : volume;
    place = '/storage/$root/${id.substring(colon + 1)}';
  }
  return place.endsWith('/') ? place.substring(0, place.length - 1) : place;
}

String formatDate(int milliseconds) {
  if (milliseconds == 0) return '';
  final date = DateTime.fromMillisecondsSinceEpoch(milliseconds);
  String two(int value) => value.toString().padLeft(2, '0');
  return '${date.year}-${two(date.month)}-${two(date.day)} '
      '${two(date.hour)}:${two(date.minute)}';
}
