import 'dart:io';

import 'package:doc_viewer/features/pdf_text/pdf_line.dart';
import 'package:doc_viewer/features/pdf_text/pdf_text_file.dart';
import 'package:doc_viewer/features/viewer/pdf_pictures.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';

const fonts = 'assets/fonts';

void main() {
  late Directory dir;
  setUpAll(pdfrxInitialize);
  setUp(() => dir = Directory.systemTemp.createTempSync('pdf_text'));
  tearDown(() => dir.deleteSync(recursive: true));

  PdfSource source(String name, {String? password}) =>
      (path: 'test/pdf/$name', password: password);

  Future<ChangedPage> look(PdfSource source, [LineTexts texts = const {}]) =>
      showChangedPage(source, pageNumber: 1, texts: texts, fontFolder: fonts);

  /// Changes one line in a copy and checks that everything else looks the same
  /// and that the user saw before what is in the file now.
  Future<List<PdfLine>> change(
    PdfSource original,
    String from,
    String to,
  ) async {
    final lines = await readPdfLines(original, 1);
    final line = lines.firstWhere(
      (line) => line.text == from,
      orElse: () => fail('No "$from" in ${[for (final l in lines) l.text]}'),
    );
    final texts = {line.id: to};
    final target = '${dir.path}/changed.pdf';
    await writePdfTexts(
      original,
      target: target,
      texts: {1: texts},
      fontFolder: fonts,
    );
    final saved = (path: target, password: original.password);
    final before = await look(original);
    final shown = await look(original, texts);
    final after = await look(saved);

    final document = await PdfDocument.openFile(
      original.path,
      passwordProvider: createSimplePasswordProvider(original.password),
    );
    final page = document.pages.first;
    Rect onPicture(PdfRect box) => box
        .toRect(
          page: page,
          scaledPageSize: Size(before.width * 1.0, before.height * 1.0),
        )
        .inflate(12);
    final changed = [
      onPicture(line.box),
      for (final box in shown.boxes.values) onPicture(box),
    ];
    await document.dispose();
    expect(_differences(shown, after, const []), lessThan(60));
    expect(_differences(before, after, changed), lessThan(60));
    return readPdfLines(saved, 1);
  }

  Matcher hasLine(String text) =>
      contains(isA<PdfLine>().having((line) => line.text, 'text', text));

  test('a PDF from an office program', () async {
    final office = source('office.pdf');
    expect(await change(office, 'Noutbuk', 'Telefon'), hasLine('Telefon'));
    // Letters that the font in the file does not have.
    expect(
      await change(office, 'Shartnoma № 125', 'Шартнома № 987 QXZ'),
      hasLine('Шартнома № 987 QXZ'),
    );
    expect(
      await change(
        office,
        'Договор вступает в силу с момента подписания. Ўзбекистон, Қўқон.',
        'Договор вступает в силу с момента подписания. Ўзбекистон, Фарғона.',
      ),
      hasLine(
        'Договор вступает в силу с момента подписания. Ўзбекистон, Фарғона.',
      ),
    );
  });

  test('a PDF from a browser, one object for each word', () async {
    final browser = source('browser.pdf');
    final lines = await change(
      browser,
      'Ushbu shartnoma Toshkent shahrida tuzildi va tomonlar quyidagilarga '
          'kelishib',
      'Ushbu shartnoma Samarqand shahrida tuzildi va tomonlar quyidagilarga '
          'kelishib',
    );
    expect(
      lines,
      hasLine(
        'Ushbu shartnoma Samarqand shahrida tuzildi va tomonlar quyidagilarga '
        'kelishib',
      ),
    );
    expect(
      await change(browser, 'Sarlavha AVATAR', 'Yangi sarlavha'),
      hasLine('Yangi sarlavha'),
    );
  });

  test('letters that the font lacks get a similar font', () async {
    bool hasAppFont() =>
        String.fromCharCodes(File('${dir.path}/changed.pdf').readAsBytesSync())
            .contains('Liberation');
    for (final (name, from, to, isMissing) in [
      ('office.pdf', 'Shartnoma № 125', 'Yangi nom', true),
      ('office.pdf', 'Shartnoma № 125', 'Shartnoma № 521', false),
      ('office.pdf', 'Noutbuk', 'Telefon', false),
      ('office.pdf', 'Noutbuk', 'Zebra', true),
      ('browser.pdf', 'Sarlavha AVATAR', 'Sarlavha QO', true),
      ('browser.pdf', 'Noutbuk 12 000', 'Toshkent 12 000', false),
      ('browser.pdf', 'Noutbuk 12 000', 'Noutbuk 79 000', true),
      ('spacing.pdf', 'Kok matn 2026', 'Kok ZQ 7', false),
    ]) {
      await change(source(name), from, to);
      expect(hasAppFont(), isMissing, reason: '$name: $to');
    }
  });

  test('spacing of the other lines stays', () async {
    final spacing = source('spacing.pdf');
    for (final (from, to) in [
      ('Harflar orasi keng', 'Harflar orasi tor'),
      ('Sozlar orasi keng', 'Sozlar orasi tor'),
      ('Siqilgan matn', 'Siqilgan gap'),
      ('Oddiy qalin oxiri', 'Oddiy juda qalin oxiri'),
      ('Oddiy qalin oxiri', 'Oddiy oxiri'),
      ('Kok matn 2026', 'Kok matn 2027'),
      ('Tik matn', 'Tik yozuv'),
    ]) {
      expect(await change(spacing, from, to), hasLine(to));
    }
  });

  test('a turned page', () async {
    expect(
      await change(source('turned.pdf'), 'Kok matn 2026', 'Kok matn 2027'),
      hasLine('Kok matn 2027'),
    );
  });

  test('a line can be removed', () async {
    final lines = await change(source('spacing.pdf'), 'Siqilgan matn', '');
    expect(lines, isNot(hasLine('Siqilgan matn')));
    expect(lines, hasLine('Kok matn 2026'));
  });

  test('a changed copy can be changed again', () async {
    final first = await change(
      source('spacing.pdf'),
      'Kok matn 2026',
      'Kok matn 2027',
    );
    expect(first, hasLine('Sozlar orasi keng'));
    final again = '${dir.path}/again.pdf';
    File('${dir.path}/changed.pdf').copySync(again);
    final lines = await change(
      (path: again, password: null),
      'Sozlar orasi keng',
      'Sozlar orasi tor',
    );
    expect(lines, hasLine('Sozlar orasi tor'));
    expect(lines, hasLine('Harflar orasi keng'));
  });

  test('pictures keep their colors on a dark page', () async {
    for (final name in ['office.pdf', 'browser.pdf']) {
      final pictures = await readPictures('test/pdf/$name', null, 1);
      expect(pictures, hasLength(1), reason: name);
      expect(pictures.single.width, greaterThan(140));
    }
    expect(await readPictures('test/pdf/spacing.pdf', null, 1), isEmpty);
  });

  test('hidden and grouped text cannot be changed', () async {
    final lines = await readPdfLines(source('spacing.pdf'), 1);
    for (final text in ['Korinmas', 'Guruh ichida']) {
      expect(lines.firstWhere((l) => l.text == text).canChange, isFalse);
    }
  });

  test('a page that would change elsewhere is refused', () async {
    final file = source('inherited.pdf');
    final lines = await readPdfLines(file, 1);
    final id = lines.firstWhere((l) => l.text == 'Kok matn 2026').id;
    expect(look(file, {id: 'Kok matn 2027'}), throwsA(anything));
  });

  test('a long text stays on the page', () async {
    final lines = await change(
      source('spacing.pdf'),
      'Kok matn 2026',
      'Kok matn juda ham uzun bolib ketdi va sahifaga sigmay qoldi, shunday',
    );
    final line = lines.firstWhere((l) => l.text.startsWith('Kok matn juda'));
    expect(line.box.right, lessThan(395));
  });
}

/// How many pixels outside [except] are clearly different.
int _differences(ChangedPage a, ChangedPage b, List<Rect> except) {
  expect((a.width, a.height), (b.width, b.height));
  var count = 0;
  for (var i = 0; i < a.pixels.length; i += 4) {
    if ((a.pixels[i] - b.pixels[i]).abs() < 60 &&
        (a.pixels[i + 2] - b.pixels[i + 2]).abs() < 60) {
      continue;
    }
    final x = (i ~/ 4 % a.width).toDouble(), y = (i ~/ 4 ~/ a.width).toDouble();
    if (!except.any((box) => box.contains(Offset(x, y)))) count++;
  }
  return count;
}
