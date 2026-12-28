import 'package:doc_viewer/app/app.dart';
import 'package:doc_viewer/features/file_manager/local_file.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_folder_store.dart';
import 'fake_incoming_files.dart';
import 'fake_recent_files.dart';

Future<void> start(WidgetTester tester, FakeIncomingFiles incoming) async {
  await tester.pumpWidget(
    DocumentViewerApp(
      recent: FakeRecentFiles(),
      pickFile: () async => null,
      folders: FakeFolderStore(),
      incoming: incoming,
    ),
  );
  await tester.pumpAndSettle();
}

LocalFile file(String name) => LocalFile(name: name, path: '/none', size: 1);

void main() {
  testWidgets('a file that starts the app is shown, back returns to its app', (
    tester,
  ) async {
    final incoming = FakeIncomingFiles(file('a.dwg'));
    await start(tester, incoming);
    expect(find.text('a.dwg'), findsOneWidget);
    expect(incoming.returns, 0);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(incoming.returns, 1);
  });

  testWidgets('a file that comes later opens over an open folder', (
    tester,
  ) async {
    final incoming = FakeIncomingFiles();
    await start(tester, incoming);
    await tester.tap(find.text('Books'));
    await tester.pumpAndSettle();
    incoming.arrive(file('b.dwg'));
    await tester.pumpAndSettle();
    expect(find.text('b.dwg'), findsOneWidget);
  });

  testWidgets('a file that cannot be read shows a message', (tester) async {
    await start(tester, FakeIncomingFiles()..unreadable = true);
    expect(find.textContaining('Cannot open this file'), findsOneWidget);
  });
}
