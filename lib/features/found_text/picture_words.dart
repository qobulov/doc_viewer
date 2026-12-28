import 'dart:math';

import 'package:flutter/widgets.dart';

typedef Letter = ({
  String text,

  /// As high as its line; in sideways text, as wide.
  Rect box,
  int word,
  int line,
  int paragraph,
  bool isSideways,
});

/// Both letters are a part of it.
typedef LetterRange = ({int first, int last});

/// The words of a picture, in the order they are read.
///
/// Their places are on a page that may have been turned to make the lines
/// level; [toPicture] turns them back.
class PictureWords {
  PictureWords(
    List<Letter> letters, {
    required this.picture,
    required Size page,
    required double angle,
    required this.isUnsure,
  }) : letters = _closed(letters),
       toPicture = Matrix4.identity()
         ..translateByDouble(picture.width / 2, picture.height / 2, 0, 1)
         ..rotateZ(-angle * pi / 180)
         ..translateByDouble(-page.width / 2, -page.height / 2, 0, 1);

  final List<Letter> letters;
  final Size picture;
  final Matrix4 toPicture;

  /// The picture is hard to read, so there may be mistakes.
  final bool isUnsure;

  late final _toPage = Matrix4.inverted(toPicture);

  LetterRange get all => (first: 0, last: letters.length - 1);

  String textOf(LetterRange range) {
    final text = StringBuffer(letters[range.first].text);
    for (var i = range.first + 1; i <= range.last; i++) {
      final (before, letter) = (letters[i - 1], letters[i]);
      text
        ..write(
          letter.paragraph != before.paragraph
              ? '\n\n'
              : letter.line != before.line
              ? '\n'
              : letter.word != before.word
              ? ' '
              : '',
        )
        ..write(letter.text);
    }
    return tidyText('$text');
  }

  /// One box for each line, on the page.
  List<Rect> linesOf(LetterRange range) {
    final lines = <Rect>[];
    int? line;
    for (final letter in letters.getRange(range.first, range.last + 1)) {
      if (letter.line == line) {
        lines.last = lines.last.expandToInclude(letter.box);
      } else {
        lines.add(letter.box);
      }
      line = letter.line;
    }
    return lines;
  }

  /// The word at [point] of the picture; null when a finger there means none.
  LetterRange? wordAt(Offset point) {
    final onPage = _onPage(point);
    final box = letters[_near(onPage)].box;
    final reach = box.longestSide / 2;
    return box.inflate(reach).contains(onPage) ? wordNear(point) : null;
  }

  /// The word closest to [point] of the picture.
  LetterRange wordNear(Offset point) => _wordOf(_near(_onPage(point)));

  /// The other end of a selection that has the letter [fixed] at one end when
  /// the user drags to [point] of the picture. A letter is a part of it when
  /// more than half of it is passed.
  int endAt(Offset point, {required int fixed}) {
    final onPage = _onPage(point);
    final near = _near(onPage);
    if (near == fixed) return fixed;
    final way = onPage - letters[near].box.center;
    final reading = _directionAt(near);
    final isPassed = way.dx * reading.dx + way.dy * reading.dy > 0;
    if (near > fixed) return isPassed ? near : near - 1;
    return isPassed ? near + 1 : near;
  }

  /// First the line is found, then the letter in it.
  int _near(Offset onPage) {
    var nearest = 0;
    var least = double.infinity;
    for (final (i, letter) in letters.indexed) {
      final box = letter.box;
      final dx = max(0.0, max(box.left - onPage.dx, onPage.dx - box.right));
      final dy = max(0.0, max(box.top - onPage.dy, onPage.dy - box.bottom));
      final (along, across) = letter.isSideways ? (dy, dx) : (dx, dy);
      // The boxes of two lines may overlap.
      final fromMiddle = (box.center - onPage).distanceSquared * 1e-6;
      final distance = along * along + 100 * across * across + fromMiddle;
      if (distance < least) (nearest, least) = (i, distance);
    }
    return nearest;
  }

  LetterRange _wordOf(int letter) {
    final word = letters[letter].word;
    var (first, last) = (letter, letter);
    while (first > 0 && letters[first - 1].word == word) {
      first--;
    }
    while (last < letters.length - 1 && letters[last + 1].word == word) {
      last++;
    }
    return (first: first, last: last);
  }

  Offset _directionAt(int letter) {
    final (:first, :last) = _wordOf(letter);
    final way = letters[last].box.center - letters[first].box.center;
    if (way != Offset.zero) return way;
    return letters[letter].isSideways ? const Offset(0, 1) : const Offset(1, 0);
  }

  Offset _onPage(Offset point) => MatrixUtils.transformPoint(_toPage, point);
}

/// Letters of a word that touch each other. The reader leaves gaps between
/// them, and at times puts several in one place: then all get the same room.
List<Letter> _closed(List<Letter> letters) {
  final closed = <Letter>[];
  for (var from = 0; from < letters.length;) {
    var to = from + 1;
    while (to < letters.length && letters[to].word == letters[from].word) {
      to++;
    }
    closed.addAll(_closedWord(letters.sublist(from, to)));
    from = to;
  }
  return closed;
}

List<Letter> _closedWord(List<Letter> word) {
  if (word.length == 1) return word;
  final isSideways = word.first.isSideways;
  double start(Rect box) => isSideways ? box.top : box.left;
  double end(Rect box) => isSideways ? box.bottom : box.right;
  final area = word
      .map((letter) => letter.box)
      .reduce((all, box) => all.expandToInclude(box));
  final isBackwards = start(word.last.box) < start(word.first.box);
  final inOrder = isBackwards ? word.reversed.toList() : word;

  var edges = [
    start(area),
    for (var i = 1; i < inOrder.length; i++)
      (end(inOrder[i - 1].box) + start(inOrder[i].box)) / 2,
    end(area),
  ];
  final isGrowing = [
    for (var i = 1; i < edges.length; i++) edges[i] > edges[i - 1],
  ].every((grows) => grows);
  if (!isGrowing) {
    final room = (end(area) - start(area)) / word.length;
    edges = [for (var i = 0; i <= word.length; i++) start(area) + i * room];
  }
  final closed = [
    for (final (i, letter) in inOrder.indexed)
      (
        text: letter.text,
        box: isSideways
            ? Rect.fromLTRB(area.left, edges[i], area.right, edges[i + 1])
            : Rect.fromLTRB(edges[i], area.top, edges[i + 1], area.bottom),
        word: letter.word,
        line: letter.line,
        paragraph: letter.paragraph,
        isSideways: isSideways,
      ),
  ];
  return isBackwards ? closed.reversed.toList() : closed;
}

/// Tesseract writes the same letter as oʻ and as o‘, and № as Ne; Vision writes oʻ
/// as o' and № as Nº.
String tidyText(String text) => text
    .replaceAllMapped(RegExp("([oOgG])[‘']"), (match) => '${match[1]}ʻ')
    .replaceAll(RegExp(r'\bN[eº](?= ?\d)'), '№')
    .replaceAll(RegExp(r'[ \t]+\n'), '\n')
    .replaceAll(RegExp(r'\n{3,}'), '\n\n')
    .trim();
