import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:doc_viewer/features/found_text/found_text_page.dart';
import 'package:doc_viewer/features/found_text/picture_reader.dart';
import 'package:doc_viewer/features/found_text/picture_text.dart';
import 'package:doc_viewer/features/found_text/picture_view.dart';
import 'package:doc_viewer/features/found_text/picture_words.dart';
import 'package:doc_viewer/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as pictures;

const channel = MethodChannel('doc_viewer/text');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];

  void answer(Map<String, Object> found) =>
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return call.method == 'read' ? found : null;
      });

  setUp(calls.clear);
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('one sign for the Uzbek oʻ and gʻ, without empty space', () {
    expect(
      tidyText(' to‘liq  \nGʻolib og\'ir\n\n\n\n‘quoted’\n'),
      'toʻliq\nGʻolib ogʻir\n\n‘quoted’',
    );
  });

  test('the sign of a number', () {
    expect(
      tidyText('Договор Ne 125, Ne7, Nº 8, Nega 5'),
      'Договор № 125, №7, № 8, Nega 5',
    );
  });

  /// Letters with gaps of four pixels between [left] and [right].
  List<int> letters(int count, int left, int right, int top, List<int> place) {
    final room = (right - left) ~/ count;
    return [
      for (var i = 0; i < count; i++) ...[
        left + i * room + (i == 0 ? 0 : 2),
        top,
        left + (i + 1) * room - (i == count - 1 ? 0 : 2),
        top + 40,
        ...place,
        0,
      ],
    ];
  }

  /// Two lines of one paragraph and a third line of another.
  Map<String, Object> found({int confidence = 93, double angle = 0}) => {
    'texts': [
      for (final word in ['Salom', 'dunyo', 'to‘liq', 'Xayr'])
        ...word.split(''),
    ],
    'places': Int32List.fromList([
      ...letters(5, 100, 300, 100, [0, 0, 0]),
      ...letters(5, 320, 500, 100, [1, 0, 0]),
      ...letters(6, 100, 280, 160, [2, 1, 0]),
      ...letters(4, 100, 260, 300, [3, 2, 1]),
    ]),
    'confidence': confidence,
    'width': 600,
    'height': 400,
    'angle': angle,
  };
  GrayPicture paper() => (pixels: Uint8List(1), width: 600, height: 400);

  test('what is hardly a text is none', () async {
    answer(found(confidence: 25));
    expect(await PictureText.read(paper()), isNull);
    answer(found(confidence: 60));
    expect((await PictureText.read(paper()))!.isUnsure, isTrue);
    answer(found());
    expect((await PictureText.read(paper()))!.isUnsure, isFalse);
  });

  test('selected words keep their lines and paragraphs', () async {
    answer(found());
    final words = (await PictureText.read(paper()))!;
    expect(words.textOf(words.all), 'Salom dunyo\ntoʻliq\n\nXayr');
    expect(words.textOf((first: 5, last: 15)), 'dunyo\ntoʻliq');
    expect(words.linesOf((first: 0, last: 15)), const [
      Rect.fromLTRB(100, 100, 500, 140),
      Rect.fromLTRB(100, 160, 280, 200),
    ]);
  });

  test('the word under the finger', () async {
    answer(found());
    final words = (await PictureText.read(paper()))!;
    const salom = (first: 0, last: 4);
    expect(words.wordAt(const Offset(200, 120)), salom);
    expect(words.wordAt(const Offset(550, 380)), isNull);
    // Right of a short line, closer to the line above.
    expect(words.wordNear(const Offset(420, 170)), (first: 10, last: 15));

    answer(found(angle: 180));
    final turned = (await PictureText.read(paper()))!;
    expect(turned.wordAt(const Offset(400, 280)), salom);
    expect(turned.wordAt(const Offset(200, 120)), isNull);
  });

  test('an end moves over a letter when half of it is passed', () async {
    answer(found());
    final words = (await PictureText.read(paper()))!;
    // The letters of "Salom" are 40 wide, from 100.
    String to(double x, {required int fixed}) {
      final end = words.endAt(Offset(x, 138), fixed: fixed);
      return words.textOf((first: min(fixed, end), last: max(fixed, end)));
    }

    expect(to(300, fixed: 0), 'Salom');
    expect(to(285, fixed: 0), 'Salom');
    expect(to(275, fixed: 0), 'Salo');
    expect(to(110, fixed: 0), 'S');
    expect(to(100, fixed: 4), 'Salom');
    expect(to(125, fixed: 4), 'alom');
    expect(to(290, fixed: 4), 'm');
  });

  test('letters in one place share the word; sideways text too', () {
    Letter letter(String text, Rect box, {bool isSideways = false}) => (
      text: text,
      box: box,
      word: 0,
      line: 0,
      paragraph: 0,
      isSideways: isSideways,
    );
    PictureWords page(List<Letter> letters) => PictureWords(
      letters,
      picture: const Size(100, 100),
      page: const Size(100, 100),
      angle: 0,
      isUnsure: false,
    );
    const whole = Rect.fromLTRB(10, 10, 40, 20);
    final piled = page([
      for (final text in 'abc'.split('')) letter(text, whole),
    ]);
    expect(piled.letters.map((letter) => letter.box.left), [10, 20, 30]);

    // Read from the bottom to the top.
    final sideways = page([
      letter('a', const Rect.fromLTRB(10, 70, 20, 88), isSideways: true),
      letter('b', const Rect.fromLTRB(10, 50, 20, 66), isSideways: true),
      letter('c', const Rect.fromLTRB(10, 30, 20, 48), isSideways: true),
    ]);
    expect(sideways.letters.map((letter) => letter.text).join(), 'abc');
    expect(sideways.letters[1].box, const Rect.fromLTRB(10, 49, 20, 68));
    expect(sideways.endAt(const Offset(15, 52), fixed: 0), 1);
    expect(sideways.endAt(const Offset(15, 64), fixed: 0), 0);
  });

  test('gray for both orders of colors, white where nothing is', () async {
    final red = Uint8List.fromList([255, 0, 0, 255, 0, 0, 0, 0]);
    expect(await toGray(red, red: 0), [76, 255]);
    final alsoRed = Uint8List.fromList([0, 0, 255, 255, 0, 0, 0, 0]);
    expect(await toGray(alsoRed, red: 2), [76, 255]);
  });

  test('a photo is turned the way the camera was held', () async {
    final photo = pictures.Image(width: 900, height: 600);
    pictures.fill(photo, color: pictures.ColorRgb8(255, 255, 255));
    // Dark on the left; after a quarter turn to the right, on the top.
    pictures.fillRect(
      photo,
      x1: 0,
      y1: 0,
      x2: 300,
      y2: 599,
      color: pictures.ColorRgb8(0, 0, 0),
    );
    photo.exif.imageIfd.orientation = 6;
    final gray = await grayOf(pictures.encodeJpg(photo));
    expect((gray.width, gray.height), (600, 900));
    expect(gray.pixels[50 * 600 + 300], lessThan(40));
    expect(gray.pixels[800 * 600 + 300], greaterThan(215));
  });

  test('small pictures grow, large ones shrink', () {
    expect(scaleFor(100000), 2);
    expect(scaleFor(2000000), 1);
    expect(scaleFor(4 * maxTextPixels), 0.5);
  });

  Widget app(Widget home, {String language = 'en'}) => MaterialApp(
    locale: Locale(language),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: home,
  );

  /// Answers with what was copied last.
  String? Function() watchClipboard() {
    String? copied;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = call.arguments['text'];
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    return () => copied;
  }

  Future<void> openText(
    WidgetTester tester,
    String text, {
    String language = 'en',
    bool isUnsure = false,
  }) async {
    await tester.pumpWidget(
      app(
        language: language,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showFoundText(
              context,
              name: 'rasm',
              text: text,
              isUnsure: isUnsure,
            ),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
  }

  /// A picture of 600 x 400, shown from (0, 100) to (600, 500).
  Future<PictureReader> openPicture(
    WidgetTester tester, {
    String language = 'en',
    Size screen = const Size(600, 600),
  }) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final reader = PictureReader();
    addTearDown(reader.dispose);
    late BuildContext context;
    await tester.pumpWidget(
      app(
        language: language,
        Scaffold(
          body: Builder(
            builder: (inside) {
              context = inside;
              return PictureView(reader: reader, picture: const SizedBox());
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await reader.read(context, () async => paper());
    await tester.pumpAndSettle();
    return reader;
  }

  testWidgets('a tap selects a word, and it is copied', (tester) async {
    final copied = watchClipboard();
    answer(found());
    final reader = await openPicture(tester);
    await tester.tapAt(const Offset(200, 220));
    await tester.pumpAndSettle();
    expect(reader.selectedText, 'Salom');
    await tester.tapAt(const Offset(550, 480));
    await tester.pumpAndSettle();
    expect(reader.selection, isNull);
    expect(find.text('Copy'), findsNothing);

    await tester.tapAt(const Offset(200, 220));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();
    expect(copied(), 'Salom');
    expect(reader.selection, isNull);
  });

  testWidgets('two taps enlarge, and the words stay under the finger', (
    tester,
  ) async {
    answer(found());
    final reader = await openPicture(tester);
    reader.close();
    await tester.pump();
    await tester.tapAt(const Offset(200, 220));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tapAt(const Offset(200, 220));
    await tester.pumpAndSettle();
    await reader.read(
      tester.element(find.byType(PictureView)),
      () async => paper(),
    );
    await tester.pumpAndSettle();
    // Here is "dunyo" when the picture is small.
    await tester.tapAt(const Offset(450, 220));
    await tester.pumpAndSettle();
    expect(reader.selectedText, 'Salom');
  });

  testWidgets('holding and dragging selects more, in both directions', (
    tester,
  ) async {
    answer(found());
    final reader = await openPicture(tester);
    final finger = await tester.startGesture(const Offset(400, 220));
    await tester.pump(const Duration(seconds: 1));
    expect(reader.selectedText, 'dunyo');
    await finger.moveTo(const Offset(150, 420));
    await tester.pump();
    expect(reader.selectedText, 'dunyo\ntoʻliq\n\nXayr');
    expect(find.text('Copy'), findsNothing);
    await finger.moveTo(const Offset(150, 220));
    await tester.pump();
    expect(reader.selectedText, 'Salom dunyo');
    await finger.up();
    await tester.pumpAndSettle();
    expect(find.text('Copy'), findsOneWidget);
  });

  testWidgets('the handles move the ends, also past each other', (
    tester,
  ) async {
    answer(found());
    final reader = await openPicture(tester);
    await tester.tapAt(const Offset(400, 220));
    await tester.pumpAndSettle();
    // Hangs at the right end of the line, a little below it.
    final finger = await tester.startGesture(const Offset(510, 251));
    await finger.moveBy(const Offset(-30, 30));
    await tester.pump();
    expect(find.byType(RawMagnifier), findsOneWidget);
    // The middle of the second line: after the third of its six letters.
    await finger.moveTo(const Offset(200, 311));
    await tester.pump();
    expect(reader.selectedText, 'dunyo\ntoʻ');
    await finger.moveTo(const Offset(190, 251));
    await tester.pump();
    expect(reader.selectedText, 'lom d');
    await finger.up();
    await tester.pumpAndSettle();
    expect(find.byType(RawMagnifier), findsNothing);
    expect(find.text('Select all'), findsOneWidget);
    await tester.tap(find.text('Select all'));
    await tester.pumpAndSettle();
    expect(reader.selection, (first: 0, last: 19));
  });

  testWidgets('leaving stops the reading; the second time nothing is read', (
    tester,
  ) async {
    answer(found());
    final reader = PictureReader();
    late BuildContext context;
    await tester.pumpWidget(
      app(
        Scaffold(
          body: Builder(
            builder: (inside) {
              context = inside;
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    final source = Completer<GrayPicture>();
    final first = reader.read(context, () => source.future);
    expect(reader.isReading, isTrue);
    reader.close();
    await tester.pump();
    expect(calls.map((call) => call.method), ['stop']);
    source.complete(paper());
    await first;
    expect(reader.isOn, isFalse);

    if (!context.mounted) return;
    await reader.read(context, () async => paper());
    expect(reader.words, isNotNull);
    reader.close();
    calls.clear();
    if (!context.mounted) return;
    await reader.read(context, () async => paper());
    expect(reader.words, isNotNull);
    expect(calls, isEmpty);
    reader.dispose();
  });

  testWidgets('a picture without text and a failure are told', (tester) async {
    answer(found(confidence: 10));
    expect((await openPicture(tester)).isOn, isFalse);
    expect(find.textContaining('No text found'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => throw PlatformException(code: 'text'),
    );
    expect((await openPicture(tester)).isOn, isFalse);
    expect(find.text('Cannot read the text'), findsOneWidget);
  });

  testWidgets('the corrected text is copied and nothing is asked after it', (
    tester,
  ) async {
    final copied = watchClipboard();
    await openText(tester, 'Salon');
    await tester.enterText(find.byType(TextField), 'Salom');
    await tester.pump();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    final l10n = lookupAppLocalizations(const Locale('en'));
    await tester.tap(find.text(l10n.keepEditing));
    await tester.pumpAndSettle();
    expect(find.text('Salom'), findsOneWidget);

    await tester.tap(find.text('Copy'));
    await tester.pump();
    expect(copied(), 'Salom');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('go'), findsOneWidget);
  });

  for (final language in ['en', 'uz', 'ru']) {
    testWidgets('fits on a phone in $language', (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await openText(tester, 'Matn ' * 300, isUnsure: true, language: language);
      final l10n = lookupAppLocalizations(Locale(language));
      expect(find.text(l10n.unsureText), findsOneWidget);
      expect(find.text(l10n.copy), findsOneWidget);
      await tester.pumpWidget(const SizedBox());

      answer(found());
      await openPicture(
        tester,
        language: language,
        screen: const Size(360, 740),
      );
      await tester.tapAt(const Offset(120, 322));
      await tester.pumpAndSettle();
      expect(find.text(l10n.copy), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
