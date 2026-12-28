import 'package:doc_viewer/features/book/book.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('EPUB: chapters in reading order with names', () async {
    final book = await readBook('test/books/namuna.epub');
    expect(book.chapters, hasLength(2));
    expect(book.chapters.last.title, '1. Shartnoma predmeti');
    expect(book.indexOf(book.chapters.last.path), 1);
    expect(book.chapters.last.html, contains('data:image/'));
  });

  test('FB2 in the letters of Windows, with a picture and a note', () async {
    final book = await readBook('test/books/book.fb2');
    expect(book.title, 'Namuna kitob');
    expect(
      [for (final chapter in book.chapters) chapter.title],
      ['Birinchi bob', 'Глава вторая', 'Izohlar'],
    );
    final first = book.chapters.first.html;
    expect(first, contains('<b>qalin</b>'));
    expect(first, contains('base64,iVBOR'));
    expect(first, contains('href="2#n1"'));
    // Text that looks like a tag stays text.
    expect(book.chapters[1].html, contains('&lt;b&gt;'));
  });

  test('the cover, when the book names one', () async {
    final cover = await readCover('test/books/book.fb2');
    expect(cover!.sublist(1, 4), 'PNG'.codeUnits);
    expect(await readCover('test/books/namuna.epub'), isNull);
  });

  test('another file is not a book', () {
    expect(readBook('test/office/namuna.docx'), throwsA(anything));
  });

  test('a link opens a chapter at the note', () {
    const html = '<p id="a1">Bir</p><p class="x" id=\'a\'>Ikki</p>';
    expect(htmlAt(html, 'a'), contains("id='a' tabindex="));
    expect(htmlAt(html, 'a'), contains('<p id="a1">Bir'));
    expect(htmlAt(html, 'yoʻq'), html);
    expect(htmlAt(html, ''), html);
  });
}
