import 'package:doc_viewer/features/archive/archive_files.dart';
import 'package:doc_viewer/features/viewer/text_lines.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

ArchiveEntry entry(String path, {bool isFolder = false}) => (
  index: 0,
  path: path,
  isFolder: isFolder,
  size: 5,
  modified: 0,
  isLocked: false,
  isProtected: false,
);

void main() {
  test('folders of an archive, also those without an entry', () {
    final tree = ArchiveTree([
      entry('b.txt'),
      entry('hujjat/ichki/c.pdf'),
      entry('hujjat/', isFolder: true),
      entry(r'win\d.doc'),
      entry('./e.md'),
      entry('/../f.md'),
    ]);
    List<String> names(String folder) => [
      for (final entry in tree.entriesOf(folder)) entry.name,
    ];
    expect(names(''), ['..', 'hujjat', 'win', 'b.txt', 'e.md']);
    expect(names('hujjat'), ['ichki']);
    expect(names('hujjat/ichki'), ['c.pdf']);
    expect(names('win'), ['d.doc']);
    expect(tree.fileCount, 5);
  });

  test('the compiled XML of an APK is shown as text', () async {
    const path = 'test/text/compiled.xml';
    final text = (await readLines(path)).join('\n');
    final root = XmlDocument.parse(text).rootElement;
    expect(root.getAttribute('package'), 'com.azizbek.doc_viewer');
    expect(text, contains('android:mimeType="application/pdf"'));
    expect(text, contains('<uses-permission'));
    await expectLater(
      readForEditing(path),
      throwsA(isA<DamagedTextException>()),
    );
  });
}
