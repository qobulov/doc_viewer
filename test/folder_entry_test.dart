import 'package:doc_viewer/features/file_manager/folder_entry.dart';
import 'package:doc_viewer/l10n/l10n.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_folder_store.dart';

void main() {
  test('sorting keeps folders first and turns only the field around', () {
    final entries = [
      entry('b.txt', size: 1, modified: 3),
      folder('zoo'),
      entry('A.pdf', size: 5, modified: 1),
      entry('c.txt', size: 1, modified: 2),
    ];
    List<String> names(SortField field, {bool descending = false}) => [
      for (final e in sortEntries(entries, field, descending: descending))
        e.name,
    ];
    expect(names(SortField.name), ['zoo', 'A.pdf', 'b.txt', 'c.txt']);
    expect(names(SortField.name, descending: true).first, 'zoo');
    expect(names(SortField.date), ['zoo', 'A.pdf', 'c.txt', 'b.txt']);
    expect(names(SortField.size, descending: true), [
      'zoo',
      'A.pdf',
      'b.txt',
      'c.txt',
    ]);
    expect(names(SortField.type), ['zoo', 'A.pdf', 'b.txt', 'c.txt']);
  });

  test('numbers in names are in number order', () {
    final names = ['b', 'a10', 'a2', 'a02', 'a', '10', '9', 'a2b']
      ..sort(compareNames);
    expect(names, ['9', '10', 'a', 'a02', 'a2', 'a2b', 'a10', 'b']);
  });

  test('a copy gets the first free name', () {
    expect(freeName('a.pdf', [], isFolder: false), 'a.pdf');
    expect(
      freeName('a.pdf', ['A.PDF', 'a (1).pdf'], isFolder: false),
      'a (2).pdf',
    );
    expect(freeName('v1.0', ['v1.0'], isFolder: true), 'v1.0 (1)');
    expect(freeName('.env', ['.env'], isFolder: false), '.env (1)');
  });

  test('names that cannot be used', () {
    expect(nameProblem('ok.pdf', ['other.pdf']), isNull);
    for (final bad in ['', '..', 'a/b', 'a:b']) {
      expect(nameProblem(bad, []), isNotNull, reason: bad);
    }
    final english = lookupAppLocalizations(const Locale('en'));
    expect(
      nameProblem('OTHER.pdf', ['other.pdf'])!(english),
      contains('already'),
    );
  });

  test('a folder is inside itself and its parents only', () {
    String uri(String path) => folder(path).uri;
    expect(isInside(uri('Books'), uri('Books')), isTrue);
    expect(isInside(uri('Books/Old/2020'), uri('Books')), isTrue);
    expect(isInside(uri('Books2'), uri('Books')), isFalse);
    expect(isInside(uri('Books'), uri('Books/Old')), isFalse);
  });

  test('the same folder is known by its path and through the picker', () {
    String picked(String id) =>
        'content://com.android.externalstorage.documents/tree/x/document/'
        '${Uri.encodeComponent(id)}';
    const device = 'file:///storage/emulated/0/Books/';
    expect(isInside(device, picked('primary:Books')), isTrue);
    expect(isInside(picked('primary:Books/Old'), device), isTrue);
    expect(isInside(picked('primary:Books2'), device), isFalse);
    expect(isInside(picked('1A-2B:Books'), device), isFalse);
    expect(
      isInside('file:///storage/1A-2B/Books/My%20one/', picked('1A-2B:Books')),
      isTrue,
    );
    expect(
      isInside('file:///storage/1A-2B/Books/My%20one/a.txt', device),
      isFalse,
    );
  });
}
