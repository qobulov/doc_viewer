import 'package:doc_viewer/features/archive/archive_viewer.dart';
import 'package:doc_viewer/features/file_manager/local_file.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Answers like Archives.kt for an archive with protected names of files.
Future<Object?> answer(MethodCall call) async {
  final arguments = call.arguments as Map<Object?, Object?>;
  if (arguments['password'] != 'sinov1') {
    throw PlatformException(code: 'password');
  }
  return [
    {
      'index': 0,
      'path': 'sir.txt',
      'isFolder': false,
      'size': 5,
      'modified': 0,
      'isLocked': true,
      'isProtected': true,
    },
  ];
}

/// The progress behind the password dialog never stops, so no pumpAndSettle.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('doc_viewer/archive'),
          answer,
        );
  });

  Future<void> start(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ArchiveViewer(
          file: LocalFile(name: 'a.rar', path: '/none', size: 1),
          openFile: (_, _) {},
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> enter(WidgetTester tester, String password) async {
    await tester.enterText(find.byType(TextField), password);
    await tester.tap(find.text('Open'));
    await settle(tester);
  }

  testWidgets('a wrong password is asked for again', (tester) async {
    await start(tester);
    expect(find.text('This archive is protected'), findsOneWidget);
    await enter(tester, 'xato');
    expect(find.text('Wrong password'), findsOneWidget);
    expect(find.text('sir.txt'), findsNothing);
    await enter(tester, 'sinov1');
    expect(find.text('sir.txt'), findsOneWidget);
  });

  testWidgets('the password can be given after a cancel', (tester) async {
    await start(tester);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    await tester.tap(find.text('Enter the password'));
    await settle(tester);
    await enter(tester, 'sinov1');
    expect(find.text('sir.txt'), findsOneWidget);
  });
}
