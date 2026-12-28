import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import 'picture_text.dart';
import 'picture_words.dart';

/// The text of the picture on the screen and what the user selects of it.
class PictureReader extends ChangeNotifier {
  /// Kept when the user leaves the text: the second time nothing is read.
  PictureWords? _found;
  bool _isShown = false;
  bool _isDisposed = false;

  /// Changes when the user leaves before the end.
  int _reading = 0;
  LetterRange? _selection;

  /// Null while the picture is being read or only looked at.
  PictureWords? get words => _isShown ? _found : null;
  bool get isOn => _isShown;
  bool get isReading => _isShown && _found == null;
  LetterRange? get selection => _selection;

  String get selectedText => _found!.textOf(_selection!);

  /// Reads the picture from [source] and tells the user when it has no text.
  /// False when there is nothing to select.
  Future<bool> read(
    BuildContext context,
    Future<GrayPicture> Function() source,
  ) async {
    if (_isShown) return true;
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    final reading = ++_reading;
    _isShown = true;
    notifyListeners();
    if (_found != null) return true;
    String? message;
    try {
      final picture = await source();
      // Nothing to stop yet when the user left before this.
      if (_isDisposed || reading != _reading) return true;
      final found = await PictureText.read(picture);
      if (_isDisposed || reading != _reading) return true;
      _found = found;
      if (found == null) {
        message = '${l10n.noTextFound}. ${l10n.noTextFoundDetail}';
      }
    } catch (_) {
      if (_isDisposed || reading != _reading) return true;
      message = l10n.cannotReadText;
    }
    if (_found == null) _isShown = false;
    notifyListeners();
    if (message != null) {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
    return _isShown;
  }

  /// The letters between two, whichever of them comes first.
  void select(int one, int other) {
    final range = one < other
        ? (first: one, last: other)
        : (first: other, last: one);
    if (range == _selection) return;
    _selection = range;
    notifyListeners();
  }

  void selectAll() => select(0, _found!.letters.length - 1);

  void clear() {
    if (_selection == null) return;
    _selection = null;
    notifyListeners();
  }

  /// Back to the picture alone.
  void close() {
    if (!_isShown) return;
    if (isReading) PictureText.stop().ignore();
    _reading++;
    _isShown = false;
    _selection = null;
    notifyListeners();
  }

  @override
  void dispose() {
    if (isReading) PictureText.stop().ignore();
    _isDisposed = true;
    super.dispose();
  }
}
