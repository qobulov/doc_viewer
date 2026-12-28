import 'package:doc_viewer/app/app.dart';
import 'package:doc_viewer/features/file_manager/local_file.dart';
import 'package:doc_viewer/features/markdown/markdown_reader.dart';
import 'package:doc_viewer/features/markdown/markdown_view.dart';
import 'package:doc_viewer/features/viewer/viewer_scaffold.dart';
import 'package:doc_viewer/shared/panes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_folder_store.dart';
import 'fake_incoming_files.dart';
import 'fake_recent_files.dart';

const _wide = Size(1280, 800);
const _tall = Size(800, 1280);
const _hint = 'Tap a file to see it here';

void setSize(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
}

Future<void> openBooks(WidgetTester tester) async {
  await tester.pumpWidget(
    DocumentViewerApp(
      recent: FakeRecentFiles(),
      incoming: FakeIncomingFiles(),
      folders: FakeFolderStore([entry('a.dwg'), entry('b.dwg')]),
      pickFile: () async => null,
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Books'));
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> systemBack(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

Finder inViewer(String text) =>
    find.descendant(of: find.byType(ViewerScaffold), matching: find.text(text));

/// A viewer in a mode that ends only when the user agrees.
class _Editing extends StatefulWidget {
  const _Editing(this.mayLeave);

  final bool Function() mayLeave;

  @override
  State<_Editing> createState() => _EditingState();
}

class _EditingState extends State<_Editing> {
  bool _isEditing = true;

  @override
  Widget build(BuildContext context) => ViewerScaffold(
    file: LocalFile(name: 'draft.txt', path: '', size: 1),
    modeBar: _isEditing ? AppBar(title: const Text('Editing')) : null,
    onCloseMode: () async {
      if (widget.mayLeave()) setState(() => _isEditing = false);
    },
    body: const SizedBox(),
  );
}

void main() {
  testWidgets('a wide screen shows the folder and the file', (tester) async {
    setSize(tester, _wide);
    await openBooks(tester);
    expect(find.text(_hint), findsOneWidget);

    await tap(tester, find.text('a.dwg'));
    expect(inViewer('a.dwg'), findsOneWidget);
    expect(find.text('b.dwg'), findsOneWidget);

    // From file to file without going back.
    await tap(tester, find.text('b.dwg'));
    expect(inViewer('b.dwg'), findsOneWidget);
    expect(inViewer('a.dwg'), findsNothing);

    await tap(tester, find.byTooltip('Close'));
    expect(find.byType(ViewerScaffold), findsNothing);
    expect(find.text(_hint), findsOneWidget);
    await systemBack(tester);
    expect(find.text('My Files'), findsOneWidget);
    expect(find.text(_hint), findsNothing);
  });

  testWidgets('back closes the file first, then the folder', (tester) async {
    setSize(tester, _wide);
    await openBooks(tester);
    await tap(tester, find.text('a.dwg'));
    await systemBack(tester);
    expect(find.byType(ViewerScaffold), findsNothing);
    expect(find.text('b.dwg'), findsOneWidget);
    await systemBack(tester);
    expect(find.text('My Files'), findsOneWidget);
  });

  testWidgets('turning the device keeps the file and the folder', (
    tester,
  ) async {
    setSize(tester, _wide);
    await openBooks(tester);
    await tap(tester, find.text('a.dwg'));
    final viewer = tester.state(find.byType(ViewerScaffold));

    tester.view.physicalSize = _tall;
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(ViewerScaffold)), same(viewer));
    expect(find.text('b.dwg'), findsNothing);
    expect(tester.getSize(find.byType(ViewerScaffold)), _tall);

    tester.view.physicalSize = _wide;
    await tester.pumpAndSettle();
    expect(find.text('b.dwg'), findsOneWidget);

    tester.view.physicalSize = _tall;
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('b.dwg'), findsOneWidget);
    expect(find.byType(ViewerScaffold), findsNothing);
  });

  testWidgets('the file can take the whole wide screen', (tester) async {
    setSize(tester, _wide);
    await openBooks(tester);
    await tap(tester, find.text('a.dwg'));
    expect(tester.getSize(find.byType(ViewerScaffold)).width, 900);
    await tap(tester, find.byTooltip('Full screen'));
    expect(tester.getSize(find.byType(ViewerScaffold)), _wide);
    // The page alone; a tap brings the bars and a drag takes them away.
    final leave = find.byTooltip('Leave full screen').hitTestable();
    const middle = Offset(640, 400);
    Future<void> tapPage() async {
      await tester.tapAt(middle);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
    }

    expect(leave, findsNothing);
    await tapPage();
    expect(leave, findsOneWidget);
    expect(tester.getSize(find.byType(ViewerScaffold)), _wide);
    await tester.dragFrom(middle, const Offset(0, -60));
    await tester.pumpAndSettle();
    expect(leave, findsNothing);
    await tapPage();
    await tap(tester, leave);
    expect(find.text('b.dwg'), findsOneWidget);

    // Back leaves the full screen first and then the file.
    await tap(tester, find.byTooltip('Full screen'));
    await systemBack(tester);
    expect(find.byType(ViewerScaffold), findsOneWidget);
    expect(find.text('b.dwg'), findsOneWidget);
    await systemBack(tester);
    expect(find.byType(ViewerScaffold), findsNothing);
  });

  testWidgets('another file waits until the user leaves the changes', (
    tester,
  ) async {
    var mayLeave = false;
    await tester.pumpWidget(const MaterialApp(home: Panes(files: Scaffold())));
    final panes = tester.state<PanesState>(find.byType(Panes));
    final closed = panes.open(_Editing(() => mayLeave));
    await tester.pumpAndSettle();

    Future<bool> canLeave() async {
      final answer = panes.canLeave();
      await tester.pumpAndSettle();
      return answer;
    }

    expect(await canLeave(), isFalse);
    expect(find.text('Editing'), findsOneWidget);
    mayLeave = true;
    expect(await canLeave(), isTrue);

    panes.open(const Text('other'));
    await tester.pumpAndSettle();
    expect(await closed, isFalse);
    expect(await canLeave(), isTrue);
  });

  testWidgets('full screen keeps the bar of a mode', (tester) async {
    var mayLeave = false;
    await tester.pumpWidget(const MaterialApp(home: Panes(files: Scaffold())));
    final panes = tester.state<PanesState>(find.byType(Panes));
    panes.open(_Editing(() => mayLeave));
    await tester.pumpAndSettle();
    panes.setFull(true);
    await tester.pumpAndSettle();
    expect(find.text('Editing').hitTestable(), findsOneWidget);

    // The first back is for the mode, the second for the full screen.
    mayLeave = true;
    await systemBack(tester);
    expect(find.text('Editing'), findsNothing);
    expect(find.byTooltip('Leave full screen').hitTestable(), findsNothing);
    await systemBack(tester);
    expect(find.byTooltip('Full screen').hitTestable(), findsOneWidget);
  });

  testWidgets('text has a comfortable width and scrolls at the edge', (
    tester,
  ) async {
    setSize(tester, _wide);
    final blocks = await tester.runAsync(
      () => readMarkdown([
        for (var n = 0; n < 80; n++) ...['word ' * 60, ''],
      ]),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MarkdownView(blocks: blocks!, start: 0, onLink: (_) {}),
        ),
      ),
    );
    final first = find.textContaining('word').first;
    final before = tester.getRect(first);
    expect(before.width, lessThanOrEqualTo(760));
    expect(before.center.dx, closeTo(_wide.width / 2, 30));
    await tester.dragFrom(const Offset(20, 400), const Offset(0, -40));
    await tester.pump();
    expect(tester.getRect(first).top, lessThan(before.top));
  });
}
