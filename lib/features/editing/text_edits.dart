import 'package:flutter/foundation.dart';

/// The new texts of the pieces of a document that the user has changed. The
/// document itself is only read; the changes are written into a copy.
class TextEdits<K> extends ChangeNotifier {
  final _texts = <K, String>{};
  final _history = <(K, String?)>[];

  bool get isEmpty => _history.isEmpty;

  Map<K, String> get texts => Map.unmodifiable(_texts);

  String? operator [](K key) => _texts[key];

  void change(K key, String text) {
    _history.add((key, _texts[key]));
    _texts[key] = text;
    notifyListeners();
  }

  void undo() {
    if (_history.isEmpty) return;
    final (key, before) = _history.removeLast();
    before == null ? _texts.remove(key) : _texts[key] = before;
    notifyListeners();
  }

  void clear() {
    _texts.clear();
    _history.clear();
    notifyListeners();
  }
}
