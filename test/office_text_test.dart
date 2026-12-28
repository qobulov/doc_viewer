import 'dart:io';

import 'package:archive/archive.dart';
import 'package:doc_viewer/features/office/docx_reader.dart';
import 'package:doc_viewer/features/office/paragraph_text.dart';
import 'package:doc_viewer/features/office/pptx_reader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

const docx = 'test/office/namuna.docx';
const pptx = 'test/office/namuna.pptx';

XmlElement paragraph(String content) =>
    XmlDocument.parse('<w:body xmlns:w="w">$content</w:body>')
        .rootElement
        .childElements
        .first;

/// The text and the settings of each run.
List<String> runs(XmlElement paragraph) => [
  for (final node in textNodes(paragraph))
    '${nodeText(node)}|${node.parentElement!.childElements.first.innerXml}',
];

List<DocParagraph> paragraphs(List<DocBlock> blocks) => [
  for (final block in blocks)
    ...switch (block) {
      DocParagraph() => [block],
      DocRow() => [for (final cell in block.cells) ...paragraphs(cell.blocks)],
    },
];

Map<String, List<int>> parts(String path) => {
  for (final file in ZipDecoder().decodeBytes(File(path).readAsBytesSync()))
    file.name: file.readBytes()!,
};

void main() {
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync('office'));
  tearDown(() => folder.deleteSync(recursive: true));

  group('text of a paragraph', () {
    const mixed =
        '<w:p><w:r><w:t>Salom </w:t></w:r>'
        '<w:r><w:rPr><w:b/></w:rPr><w:t>dunyo</w:t></w:r>'
        '<w:r><w:t> bugun</w:t></w:r></w:p>';

    test('keeps the look of the parts that stay', () {
      final p = paragraph(mixed);
      setParagraphText(p, 'Salom DUNYO! bugun');
      expect(paragraphText(p), 'Salom DUNYO! bugun');
      expect(runs(p)[1], 'DUNYO!|<w:b/>');
      expect(textNodes(p).first.innerText, 'Salom ');
      expect(textNodes(p).last.innerText, ' bugun');
    });

    test('can be removed and written again', () {
      final p = paragraph(mixed);
      setParagraphText(p, '');
      expect(paragraphText(p), '');
      setParagraphText(p, 'yangi');
      expect(paragraphText(p), 'yangi');
    });

    test('goes into an empty paragraph with its look', () {
      final p = paragraph('<w:p><w:pPr><w:rPr><w:i/></w:rPr></w:pPr></w:p>');
      setParagraphText(p, 'bir\tikki');
      expect(paragraphText(p), 'bir\tikki');
      expect(p.toXmlString(), contains('<w:r><w:rPr><w:i/></w:rPr>'));
      expect(p.toXmlString(), contains('<w:tab/>'));
    });

    test('a new line makes a new paragraph', () {
      final p = paragraph(
        '<w:p w14:paraId="1" xmlns:w14="x"><w:pPr><w:jc w:val="center"/>'
        '<w:sectPr/></w:pPr><w:r><w:t>birikki</w:t></w:r>'
        '<w:r><w:rPr><w:b/></w:rPr><w:t>uch</w:t></w:r></w:p>',
      );
      setParagraphText(p, 'bir\nikki\nuch');
      final all = [...p.parentElement!.childElements];
      expect(all.map(paragraphText), ['bir', 'ikki', 'uch']);
      expect(all.map((e) => '$e'.contains('w:jc')), everyElement(isTrue));
      expect(all.map((e) => '$e'.contains('sectPr')), [false, false, true]);
      expect(all.map((e) => '$e'.contains('paraId')), [true, false, false]);
      expect('${all.last}', contains('<w:b/>'));
      expect('${all.first}', isNot(contains('<w:b/>')));
    });

    test('tabs and line breaks can be removed; emoji stay whole', () {
      final p = paragraph(
        '<w:p><w:r><w:t>a</w:t><w:tab/><w:t>b</w:t><w:br/><w:t>😀</w:t>'
        '</w:r></w:p>',
      );
      expect(paragraphText(p), 'a\tb$lineBreak😀');
      setParagraphText(p, 'ab😁');
      expect(paragraphText(p), 'ab😁');
      expect('$p', isNot(contains('w:tab')));
    });
  });

  test('Word: read, change, read again', () async {
    final before = paragraphs(await readDocx(docx));
    expect(before.first.text.text, 'Shartnoma №15');
    expect(before.expand((p) => p.images), hasLength(1));
    expect(
      before.map((p) => p.text.marker).where((marker) => marker.isNotEmpty),
      ['1.', '2.', '3.', '•', '•'],
    );
    final price = before.firstWhere((p) => p.text.text == '12 000 000');
    final target = '${folder.path}/copy.docx';
    await writeParagraphs(
      source: docx,
      target: target,
      texts: {
        before.first.text.id!: 'Shartnoma №16 & <yangi>',
        price.text.id!: '13 500 000',
      },
    );
    final after = paragraphs(await readDocx(target));
    expect(after, hasLength(before.length));
    expect(after.first.text.text, 'Shartnoma №16 & <yangi>');
    expect(after.map((p) => p.text.text), contains('13 500 000'));
    // Nothing but the text of the document is touched.
    final old = parts(docx)..remove('word/document.xml');
    final now = parts(target)..remove('word/document.xml');
    expect(now, old);
  });

  test('PowerPoint: read, change, read again', () async {
    final slides = await readPptx(pptx);
    expect(slides, hasLength(3));
    final title = slides[1].shapes.first.text.paragraphs.first;
    expect(title.text, 'Reja');
    expect(title.firstLook.size, 44);
    final cell = slides[2].shapes
        .firstWhere((shape) => shape.rows.isNotEmpty)
        .rows[1]
        .cells[2]
        .text
        .paragraphs
        .first;
    final target = '${folder.path}/copy.pptx';
    await writeParagraphs(
      source: pptx,
      target: target,
      texts: {title.id!: 'Yangi reja\nikkinchi', cell.id!: '100%'},
    );
    final after = await readPptx(target);
    expect(after[1].shapes.first.text.paragraphs.map((p) => p.text), [
      'Yangi reja',
      'ikkinchi',
    ]);
    expect(after[1].shapes, hasLength(slides[1].shapes.length));
    final table = after[2].shapes.firstWhere((shape) => shape.rows.isNotEmpty);
    expect(table.rows[1].cells[2].text.paragraphs.first.text, '100%');
  });

  test('a file that is no document is refused', () async {
    final file = File('${folder.path}/x.docx')..writeAsStringSync('salom');
    await expectLater(readDocx(file.path), throwsA(anything));
  });
}
