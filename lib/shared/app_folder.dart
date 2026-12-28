final _iosFolder = RegExp(r'^(.*/Containers/Data/Application/)([^/]+)');

/// iOS moves the files of the app to a new folder with each update. This tells
/// where the file at [path], a path or an address kept earlier, is now.
/// [current] is any path of the app; paths on Android stay as they are.
String movedWithApp(String path, String current) {
  final now = _iosFolder.firstMatch(current)?[2];
  if (now == null) return path;
  return path.replaceFirstMapped(_iosFolder, (old) => '${old[1]}$now');
}
