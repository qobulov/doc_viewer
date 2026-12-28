import 'package:doc_viewer/features/markdown/markdown_reader.dart';
import 'package:doc_viewer/features/markdown/markdown_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const source = '''
---
title: Sinov
---
# Sarlavha *kursiv*

Oddiy **qalin** va `kod`, [havola](https://example.org) <b>html</b>
davomi.

- bir
  - ichki
- [x] bajarildi
- [ ] qoldi

3. uch
4. to'rt

> iqtibos

```dart
if (a < b) print('<b>');
```

| Nomi | Narxi |
|:-----|------:|
| Olma | 12 000 |

![Rasm](a.png)

---
<!-- izoh -->
''';

void main() {
  test('all kinds of blocks', () {
    final blocks = parseMarkdown(source);
    final texts = {
      for (final block in blocks.whereType<MdText>()) block.text: block,
    };
    expect((blocks.first as MdCode).text, 'title: Sinov');
    expect(texts['Sarlavha kursiv']!.level, 1);
    final body = texts['Oddiy qalin va kod, havola html davomi.']!;
    expect(body.runs.singleWhere((run) => run.isBold).text, 'qalin');
    expect(body.runs.singleWhere((run) => run.isCode).text, 'kod');
    expect(
      body.runs.singleWhere((run) => run.link != null).link,
      'https://example.org',
    );
    expect((texts['bir']!.mark, texts['bir']!.indent), (MdMark.bullet, 1));
    expect(texts['ichki']!.indent, 2);
    expect(texts['bajarildi']!.mark, MdMark.checked);
    expect(texts['qoldi']!.mark, MdMark.unchecked);
    expect(texts["to'rt"]!.number, '4.');
    expect(texts['iqtibos']!.quote, 1);
    expect(texts, contains('[Rasm]'));
    expect((blocks[blocks.length - 1]), isA<MdRule>());
    final code = blocks.whereType<MdCode>().last;
    expect(code.text, "if (a < b) print('<b>');");
    final table = blocks.whereType<MdTable>().single;
    expect(table.aligns, [MdAlign.start, MdAlign.end]);
    expect(table.rows, hasLength(2));
  });

  testWidgets('the page, its links and the search', (tester) async {
    final links = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MarkdownView(
            blocks: parseMarkdown(source),
            start: 0,
            highlight: RegExp('qalin va'),
            onLink: links.add,
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.textContaining('# '), findsNothing);
    expect(find.byIcon(Icons.check_box_rounded), findsOneWidget);
    await tester.tapOnText(find.textRange.ofSubstring('havola'));
    expect(links, ['https://example.org']);
  });
}
