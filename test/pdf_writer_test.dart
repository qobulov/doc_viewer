import 'dart:io';

import 'package:doc_viewer/features/pdf_markup/pdf_writer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';

/// A page as pictured, one pixel for each point.
class Picture {
  Picture(this.width, this.pixels);

  final int width;
  final List<int> pixels;

  /// (red, green, blue)
  (int, int, int) at(double x, double y) {
    final i = (y.round() * width + x.round()) * 4;
    return (pixels[i + 2], pixels[i + 1], pixels[i]);
  }
}

void main() {
  late Directory dir;
  setUpAll(pdfrxInitialize);
  setUp(() => dir = Directory.systemTemp.createTempSync('writer'));
  tearDown(() => dir.deleteSync(recursive: true));

  Future<PdfDocument> open(String path, String? password) =>
      PdfDocument.openFile(
        path,
        passwordProvider: createSimplePasswordProvider(password),
      );

  /// Adds a red line from (100, 100) to (200, 100) and a yellow box around
  /// (50–70, 200–220), both measured on the page as the user sees it.
  Future<Picture> mark(String name, {String? password}) async {
    final source = 'test/pdf/$name';
    final original = await open(source, password);
    final page = original.pages.first;
    PdfPoint at(double x, double y) => Offset(x, y).toPdfPoint(page: page);
    final target = '${dir.path}/marked.pdf';
    await writePathsToPdf(
      source: source,
      target: target,
      password: password,
      paths: [
        PdfPath(
          pageNumber: 1,
          points: [at(100, 100), at(200, 100)],
          color: 0xFFFF0000,
          lineWidth: 6,
        ),
        PdfPath(
          pageNumber: 1,
          points: [at(50, 200), at(70, 200), at(70, 220), at(50, 220)],
          color: 0xFFFFFF00,
          isHighlight: true,
        ),
      ],
    );
    await original.dispose();

    final copy = await open(target, password);
    final picture = await copy.pages.first.render(backgroundColor: 0xFFFFFFFF);
    final result = Picture(picture!.width, [...picture.pixels]);
    picture.dispose();
    await copy.dispose();
    return result;
  }

  void expectMarks(Picture picture) {
    expect(picture.at(150, 100), (255, 0, 0));
    expect(picture.at(150, 92), (255, 255, 255));
    expect(picture.at(60, 210), (255, 255, 0));
    expect(picture.at(80, 210), (255, 255, 255));
  }

  for (final name in ['plain', 'rotated', 'cropped', 'unbalanced']) {
    test('marks are where the user put them: $name', () async {
      expectMarks(await mark('$name.pdf'));
    });
  }

  test('a protected file keeps its password', () async {
    expectMarks(await mark('protected.pdf', password: '1234'));
    await expectLater(
      open('${dir.path}/marked.pdf', null),
      throwsA(isA<PdfException>()),
    );
  });

  test('the original is not changed, and its text stays in the copy', () async {
    final before = File('test/pdf/plain.pdf').readAsBytesSync();
    await mark('plain.pdf');
    expect(File('test/pdf/plain.pdf').readAsBytesSync(), before);
    final size = File('${dir.path}/marked.pdf').lengthSync();
    expect(size, lessThan(before.length * 1.5));
    final copy = await open('${dir.path}/marked.pdf', null);
    final text = await copy.pages.first.loadStructuredText();
    expect(text.fullText, contains('Hello world'));
    await copy.dispose();
  });

  test('a file that cannot be opened is reported', () {
    expect(
      writePathsToPdf(
        source: 'test/pdf/protected.pdf',
        target: '${dir.path}/x.pdf',
        paths: const [],
      ),
      throwsA(anything),
    );
  });
}
