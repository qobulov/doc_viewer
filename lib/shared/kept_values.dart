import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../features/file_manager/local_file.dart';

/// Small things the app remembers: choices such as the size of the text, and
/// where the user stopped in a book or a film.
class KeptValues {
  KeptValues({this._parent});

  /// The one of the app. Nothing is written before [load].
  static KeptValues instance = KeptValues();

  static Future<void> load() async {
    final values = KeptValues(parent: getApplicationSupportDirectory);
    try {
      final text = await (await values._file())!.readAsString();
      values._values.addAll((jsonDecode(text) as Map).cast<String, Object>());
    } on Object {
      // The first start, or a damaged file.
    }
    instance = values;
  }

  static const _maxPlaces = 300;
  static const _place = 'place:';

  final Future<Directory> Function()? _parent;
  final _values = <String, Object>{};
  Timer? _writing;

  T? get<T extends Object>(String key) {
    final value = _values[key];
    return value is T ? value : null;
  }

  void set(String key, Object value) {
    _values[key] = value;
    // A film changes its place all the time.
    _writing ??= Timer(const Duration(seconds: 1), () {
      _writing = null;
      _write().ignore();
    });
  }

  static String _keyOf(LocalFile file) => '$_place${file.name}|${file.size}';

  /// Null when the user is at the start.
  double? placeIn(LocalFile file) => get<num>(_keyOf(file))?.toDouble();

  void setPlace(LocalFile file, double place) {
    final key = _keyOf(file);
    // The newest is the last one.
    _values.remove(key);
    final places = _values.keys.where((key) => key.startsWith(_place)).toList();
    if (places.length >= _maxPlaces) _values.remove(places.first);
    set(key, place);
  }

  void forgetPlaces() {
    _values.removeWhere((key, _) => key.startsWith(_place));
    unawaited(_write().catchError((_) {}));
  }

  Future<File?> _file() async {
    final directory = await _parent?.call();
    return directory == null ? null : File('${directory.path}/values.json');
  }

  Future<void> _write() async {
    final file = await _file();
    if (file == null) return;
    // Through a second file, so that closing the app does not leave half of it.
    final draft = File('${file.path}.new');
    await draft.writeAsString(jsonEncode(_values));
    await draft.rename(file.path);
  }
}
