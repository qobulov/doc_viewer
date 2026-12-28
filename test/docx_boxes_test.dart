import 'dart:io';

import 'package:archive/archive.dart';
import 'package:doc_viewer/features/office/docx_reader.dart';
import 'package:doc_viewer/features/office/docx_view.dart';
import 'package:doc_viewer/features/office/paragraph_text.dart';
import 'package:doc_viewer/features/office/shape_outline.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _emu = 12700;

String _text(String text) => '<w:p><w:r><w:t>$text</w:t></w:r></w:p>';

String _shape(String text, {String look = '', String transform = ''}) =>
    '<wps:wsp><wps:spPr>$transform<a:prstGeom prst="rect"/>$look</wps:spPr>'
    '<wps:txbx><w:txbxContent>${_text(text)}</w:txbxContent></wps:txbx>'
    '<wps:bodyPr anchor="ctr" lIns="0"/></wps:wsp>';

String _anchor(String content, Rect place, {int level = 1}) =>
    '<w:drawing><wp:anchor relativeHeight="$level" behindDoc="0">'
    '<wp:positionH relativeFrom="column"><wp:posOffset>'
    '${(place.left * _emu).round()}</wp:posOffset></wp:positionH>'
    '<wp:positionV relativeFrom="paragraph"><wp:posOffset>'
    '${(place.top * _emu).round()}</wp:posOffset></wp:positionV>'
    '<wp:extent cx="${(place.width * _emu).round()}" '
    'cy="${(place.height * _emu).round()}"/>'
    '<a:graphic><a:graphicData>$content</a:graphicData></a:graphic>'
    '</wp:anchor></w:drawing>';

String _old(String text, {String style = ''}) =>
    '<w:pict><v:shape fillcolor="#f00 [1]" stroked="f" style="$style">'
    '<v:textbox><w:txbxContent>${_text(text)}</w:txbxContent></v:textbox>'
    '</v:shape></w:pict>';

/// As Word writes it: once for new programs and once for old ones.
String _both(String text, Rect place, {String look = '', int level = 1}) =>
    '<w:r><mc:AlternateContent><mc:Choice Requires="wps">'
    '${_anchor(_shape(text, look: look), place, level: level)}'
    '</mc:Choice><mc:Fallback>${_old(text)}</mc:Fallback>'
    '</mc:AlternateContent></w:r>';

/// A shape without text.
String _drawn(String name, Rect place, {String flip = '', String ends = ''}) =>
    '<w:r>${_anchor('<wps:wsp><wps:spPr><a:xfrm $flip/>'
    '<a:prstGeom prst="$name"/><a:ln w="12700"><a:solidFill>'
    '<a:srgbClr val="0000FF"/></a:solidFill>$ends</a:ln></wps:spPr>'
    '</wps:wsp>', place)}</w:r>';

void main() {
  late Directory folder;
  setUpAll(() => folder = Directory.systemTemp.createTempSync('boxes'));
  tearDownAll(() => folder.deleteSync(recursive: true));

  /// A document with 450 points for text.
  String document(String body) {
    const types = 'http://schemas.openxmlformats.org';
    final archive = Archive()
      ..add(ArchiveFile.string('[Content_Types].xml', '<Types/>'))
      ..add(
        ArchiveFile.string(
          '_rels/.rels',
          '<Relationships><Relationship Id="1" Type="$types/officeDocument" '
              'Target="word/document.xml"/></Relationships>',
        ),
      )
      ..add(
        ArchiveFile.string(
          'word/document.xml',
          '<w:document xmlns:w="w" xmlns:wp="wp" xmlns:wps="wps" '
              'xmlns:wpg="wpg" xmlns:a="a" xmlns:mc="mc" xmlns:v="v"><w:body>'
              '$body<w:sectPr><w:pgSz w:w="11000" w:h="16000"/>'
              '<w:pgMar w:left="1000" w:right="1000" w:top="1000" '
              'w:bottom="1000"/></w:sectPr></w:body></w:document>',
        ),
      );
    final file = File('${folder.path}/boxes.docx')
      ..writeAsBytesSync(ZipEncoder().encodeBytes(archive));
    return file.path;
  }

  String textOf(DocBox box) =>
      box.blocks.expand(paragraphsIn).map((it) => it.text.text).join('/');

  const red = '<a:solidFill><a:srgbClr val="FF0000"/></a:solidFill>';
  const framed =
      '<a:noFill/><a:ln w="25400"><a:solidFill><a:prstClr val="black"/>'
      '</a:solidFill></a:ln>';

  test('text boxes are read once, at their places', () async {
    final blocks = await readDocx(
      document(
        '<w:p>'
        '${_both('Title', const Rect.fromLTWH(-20, -30, 100, 20), look: red, level: 2)}'
        '${_both('Frame', const Rect.fromLTWH(-20, -30, 200, 90), look: framed)}'
        '</w:p>${_text('After')}',
      ),
    );
    final [boxes as DocBoxes, after as DocParagraph] = blocks;
    expect(after.text.text, 'After');
    // From the box that sticks out on the left to the end of the text.
    expect(boxes.size, const Size(470, 90));
    final [frame, title] = boxes.boxes;
    expect(textOf(frame), 'Frame');
    expect(frame.look.fill, isNull);
    expect(frame.look.line, const Color(0xFF000000));
    expect(frame.look.lineWidth, 2);
    expect(textOf(title), 'Title');
    expect(title.place, const Rect.fromLTWH(0, 0, 100, 20));
    expect(title.look.fill, const Color(0xFFFF0000));
    expect(title.look.line, isNull);
    expect(title.look.vertical, 0);
    expect(title.look.padding.left, 0);
  });

  test('boxes of empty lines stay together, text stands between', () async {
    final box = _both('Box', const Rect.fromLTWH(0, 0, 50, 10));
    final blocks = await readDocx(
      document(
        '<w:p>$box</w:p><w:p/><w:p>$box</w:p>${_text('Text')}<w:p>$box</w:p>',
      ),
    );
    final [together as DocBoxes, _ as DocParagraph, last as DocBoxes] = blocks;
    // Two lines of 10 points.
    expect(together.boxes.map((box) => box.place.top), [0, 24]);
    expect(last.boxes, hasLength(1));
  });

  test('boxes in a group, and those of old programs', () async {
    const half =
        '<a:xfrm><a:off x="500" y="0"/><a:ext cx="500" cy="100"/></a:xfrm>';
    final group =
        '<wpg:wgp><wpg:grpSpPr><a:xfrm><a:off x="0" y="0"/>'
        '<a:ext cx="1" cy="1"/><a:chOff x="0" y="0"/>'
        '<a:chExt cx="1000" cy="100"/></a:xfrm></wpg:grpSpPr>'
        '${_shape('Group', transform: half)}</wpg:wgp>';
    const style = 'margin-left:1in;margin-top:0;width:100pt;height:20pt';
    final blocks = await readDocx(
      document(
        '<w:p><w:r>${_anchor(group, const Rect.fromLTWH(10, 0, 80, 40))}</w:r>'
        '<w:r>${_old('Old', style: style)}</w:r></w:p>',
      ),
    );
    final [old, grouped] = (blocks.single as DocBoxes).boxes;
    expect(textOf(grouped), 'Group');
    expect(grouped.place, const Rect.fromLTWH(50, 0, 40, 40));
    expect(textOf(old), 'Old');
    expect(old.place, const Rect.fromLTWH(72, 0, 100, 20));
    expect(old.look.fill, const Color(0xFFFF0000));
    expect(old.look.line, isNull);
  });

  test('a changed text is not left behind in the old copy', () async {
    final path = document(
      '<w:p>${_both('Before', const Rect.fromLTWH(0, 0, 90, 20))}</w:p>',
    );
    final block = (await readDocx(path)).single;
    final target = '${folder.path}/changed.docx';
    await writeParagraphs(
      source: path,
      target: target,
      texts: {paragraphsIn(block).single.text.id!: 'Now'},
    );
    final changed = (await readDocx(target)).single as DocBoxes;
    expect(textOf(changed.boxes.single), 'Now');
    final archive = ZipDecoder().decodeBytes(File(target).readAsBytesSync());
    final xml = String.fromCharCodes(
      archive.find('word/document.xml')!.readBytes()!,
    );
    expect(xml, isNot(contains('Before')));
  });

  test('lines and arrows are read, but not a frame of the page', () async {
    final arrow = _drawn(
      'straightConnector1',
      const Rect.fromLTWH(10, 20, 100, 50),
      flip: 'flipV="1"',
      ends: '<a:prstDash val="dash"/><a:tailEnd type="triangle"/>',
    );
    final frame = _drawn('rect', const Rect.fromLTWH(0, 0, 450, 700));
    final blocks = await readDocx(
      document('<w:p>$frame$arrow</w:p>${_text('Text')}'),
    );
    final [boxes as DocBoxes, _ as DocParagraph] = blocks;
    final outline = boxes.boxes.single.look.outline;
    expect(outline.endArrow, 'triangle');
    expect(outline.startArrow, isNull);
    expect(outline.dash, isNotEmpty);
    expect(boxes.boxes.single.look.line, const Color(0xFF0000FF));
    // From the lower left corner to the upper right one.
    final metric = outline.path(const Size(100, 50)).computeMetrics().single;
    expect(metric.getTangentForOffset(0)!.position, const Offset(0, 50));
    expect(
      metric.getTangentForOffset(metric.length)!.position,
      const Offset(100, 0),
    );
    // A flat one still has a height to be drawn in.
    final flat = await readDocx(
      document(
        '<w:p>${_drawn('line', const Rect.fromLTWH(0, 0, 90, 0))}</w:p>',
      ),
    );
    expect((flat.single as DocBoxes).size.height, greaterThan(0));
  });

  test('old lines, and lines at paragraphs', () async {
    const border =
        '<w:pBdr><w:bottom w:val="single" w:sz="16" w:color="FF0000"/>'
        '</w:pBdr>';
    String lined(String text) =>
        '<w:p><w:pPr>$border</w:pPr><w:r><w:t>$text</w:t></w:r></w:p>';
    final blocks = await readDocx(
      document(
        '<w:p><w:r><w:pict><v:line from="100pt,0" to="0,30pt" '
        'strokecolor="red"><v:stroke endarrow="block"/></v:line></w:pict>'
        '</w:r></w:p>${lined('One')}${lined('Two')}'
        '<w:p><w:r><w:pict><v:rect style="width:0;height:1.5pt" o:hr="t" '
        'xmlns:o="o"/></w:pict></w:r></w:p>',
      ),
    );
    final [
      line as DocBoxes,
      one as DocParagraph,
      two as DocParagraph,
      rule as DocBoxes,
    ] = blocks;
    final look = line.boxes.single.look;
    expect(look.outline.isFlippedX, isTrue);
    expect(look.outline.endArrow, 'block');
    expect(look.line, const Color(0xFFFF0000));
    // One line under both.
    expect(one.border, isNull);
    expect(two.border!.bottom.width, 2);
    expect(rule.boxes.single.place.width, 450);
  });

  testWidgets('every shape can be drawn, of any size', (tester) async {
    const names = [
      'line', 'straightConnector1', 'bentConnector2', 'bentConnector3', //
      'curvedConnector2', 'curvedConnector3', 'arc', 'leftBrace',
      'rightBrace', 'leftBracket', 'rightBracket', 'ellipse', 'roundRect',
      'triangle', 'rtTriangle', 'diamond', 'parallelogram', 'trapezoid',
      'hexagon', 'homePlate', 'chevron', 'pentagon', 'star4', 'star5',
      'star6', 'plus', 'rightArrow', 'leftArrow', 'leftRightArrow', 'upArrow',
      'downArrow', 'upDownArrow', 'wedgeRectCallout', 'wedgeEllipseCallout',
      'wedgeRoundRectCallout', 'own', 'unknown',
    ];
    for (final size in const [Size(90, 40), Size(90, 0), Size(0, 40)]) {
      await tester.pumpWidget(
        Stack(
          textDirection: TextDirection.ltr,
          children: [
            for (final name in names)
              CustomPaint(
                size: size,
                painter: ShapePainter(
                  outline: ShapeOutline(
                    name,
                    isFlippedX: true,
                    startArrow: 'oval',
                    endArrow: 'arrow',
                    dash: const [3, 1],
                  ),
                  fill: Colors.red,
                  line: Colors.black,
                  lineWidth: 1,
                ),
              ),
          ],
        ),
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('are shown on a phone, in a table and in the dark', (
    tester,
  ) async {
    final box = _both(
      'Box',
      const Rect.fromLTWH(-20, 0, 480, 40),
      look: '$red$framed',
    );
    final blocks = (await tester.runAsync(
      () => readDocx(
        document(
          '<w:p>$box</w:p><w:tbl><w:tblGrid><w:gridCol w:w="4000"/></w:tblGrid>'
          '<w:tr><w:tc><w:p>$box</w:p></w:tc></w:tr></w:tbl>',
        ),
      ),
    ))!;
    expect(await findInDocx(blocks, RegExp('Box')), hasLength(2));
    tester.view
      ..physicalSize = const Size(400, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final brightness in Brightness.values) {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: Scaffold(body: DocxView(blocks: blocks)),
        ),
      );
      await tester.pumpAndSettle();
      final texts = find.text('Box', findRichText: true);
      expect(texts, findsNWidgets(2));
      expect(tester.getRect(texts.first).left, inInclusiveRange(0, 400));
    }
  });
}
