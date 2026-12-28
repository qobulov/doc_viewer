# Doc Viewer

Offline document viewer for Android, and for the iPhone in a first version ([below](#iphone-and-ipad)). No server, no login,
no internet permission in release builds.

Opens any file. Each type has its own icon (`file_icon.dart`), pictures have a thumbnail.

| Type | Formats |
| --- | --- |
| PDF | search, text selection, contents, links, go to page, dark pages, passwords, continues on the last page |
| Word | DOCX, DOCM, DOTX (edit); DOC, ODT, RTF (read) |
| Excel | XLSX, XLSM, XLTX (edit); XLS, ODS (read) |
| PowerPoint | PPTX, PPTM, PPSX, POTX (edit); PPT, PPS, ODP (read) |
| Books | EPUB, FB2: chapters, contents, notes, text size, continues at the last place |
| Pictures | JPG, PNG, WEBP, GIF, BMP, ICO, HEIC, AVIF, SVG; TIFF, PSD, TGA are turned into PNG |
| Video, sound | what Android can decode: MP4, MKV, WEBM, MOV, MP3, M4A, OGG, FLAC, WAV … |
| Text, code | TXT, MD as a page, CSV, JSON, XML, YAML, Dockerfile, HTML as a page …, and any unknown file that is text |
| Archives | ZIP, RAR, 7Z, TAR, GZ, BZ2, XZ, ISO, CAB, DEB, RPM, APK, JAR as folders |
| Fonts, certificates | TTF, OTF; PFX, P12, CER, CRT |
| The rest | the bytes as numbers and letters, read piece by piece |

DOCX, XLSX and PPTX with a password open to read (`protected_office.dart`); the unlocked copy is deleted when the viewer
closes, and sharing sends the protected file. Not possible: DOC, XLS and PPT with a password, books protected by a shop.

Theme (`theme.dart`, `theme_setting.dart`): warm paper by day, soft charcoal by night, or as on the device. Word pages
and books get dark too (`pageColor`); pictures and slides keep their own colors.

- On a wide screen (840 dp and more) the files stand on the left and the open document on the right (`shared/panes.dart`);
  on a narrow one the document covers the files. Turning the device keeps both. Another file asks first about unsaved changes.
- iOS has its own look on the same colors: `appTheme` (sizes, bars), `shared/adaptive.dart` (menus, questions, bottom
  toolbar), `shared/app_icons.dart` (Apple's icons), `shared/grouped_list.dart` (rows on a card). A new button takes its
  icon from `AppIcons` and a new menu is an `AppMenu`, so that both systems get theirs.
- Word pages, Markdown and plain text stand in a column of about 760 dp; code uses the whole width.
- Files and folders with a star stand in "Favorites" on the home screen (`favorites.dart`). They are links to the originals;
  only a file from another app, which has no original that stays, is copied into the app until its star is taken away.
- Full screen hides the files, the bars of the viewer and those of Android. A tap shows the bars over the page, scrolling
  hides them, back leaves the full screen.
- "Continue" on the home screen shows the last documents with their first page and the page where the user stopped.
- Recent files stay after a restart: the last 30 documents, up to 500 MB, as copies in the app cache. When the original
  was changed since, it is copied again. `KeptValues` remembers places in books and films, dark pages and the text size.
- "Open with" from other apps (Telegram, mail, file managers) works for the same types; back returns to that app.
- The whole storage and memory cards can be browsed after the user turns on "All files access" in the settings (Android 11
  and newer, `device_storage.dart`). Android/data stays closed.
- Without it, folders are added through the Android Storage Access Framework (no permission): list or grid, search, sort,
  select, rename, delete, copy, move, new folder, share. There Android does not allow the storage root or Download itself. Delete is permanent.

- Video, sound, fonts and unknown files on the device are opened in place, without a copy, and do not go to recent.
- Archives: one file at a time is unpacked into the cache, or all of them into a new folder beside the archive. `Archives.kt` reads with libarchive, which knows ZIP
  passwords; RAR and 7Z with a password go to `ProtectedArchives.kt` (junrar, Commons Compress).
- Certificates (`pfx_reader.dart`): owner, issuer and dates. The private key is not decrypted, the password is not kept,
  and the file does not go to the recent files.
- HTML runs in a web view without internet and without access to other files. Links on it and in a PDF are shown and can be copied.
- Lines, arrows, text boxes and other shapes (`shape_outline.dart`) are drawn at their places in DOCX (`docx_boxes.dart`)
  and PPTX. In DOCX they stand before the paragraph they belong to; a frame around a whole page is left out.
- DOC, XLS and PPT (`office/old/`), RTF and OpenDocument (`office/open/`) are read into the same models as DOCX, XLSX
  and PPTX. Text boxes, notes and headers are left out;
  XLS shows the stored results of formulas.

Dark pages of a PDF keep pictures in their own colors; scanned pages and charts made of lines get dark.

Marking a PDF ("Mark and sign" in the viewer): the marker follows the text (a free line on scanned pages), the pen draws,
the signature is drawn once and remembered on the phone. One finger draws, two fingers move and zoom. Saving writes a
copy to share or to keep, or replaces the original when it is in an added folder. The marks become part of the page
(`pdf_writer.dart`, PDFium), so every program shows them, and a password stays. The signature is a drawing, not a
cryptographic electronic signature.

Editing ("Edit" in the viewer) saves like the marks of a PDF. Only the changed parts of a file are written again.

- PDF ("Change text"): tap a line. PDFium writes the page again, so `text_guard.dart` finds text whose spacing it would
  lose, and a page that would still look different elsewhere is refused. Letters that the font in the file lacks come from
  a similar font of the app (Liberation, `assets/fonts/`). Text does not flow to the next line. Scanned text and text in
  groups cannot be changed.
- Text: up to 100 KB as one field, larger files line by line. Encoding (UTF-8, UTF-16, Windows-1251), BOM and line ends stay.
  Of a file over 20 MB only the start is shown, without editing.
- DOCX and PPTX: tap a paragraph or a table cell. The look, pictures, headers and notes stay; a new line makes a new
  paragraph. Not possible: adding pictures or tables, changing fonts. The screen shows the content, not the exact pages.
- XLSX: tap a cell; the arrows and Enter go to the next one, numbers get a number keyboard. Formulas are calculated by `calculator.dart` (SUM, AVERAGE, IF, ROUND and other common ones), but only
  where it gets the same result as the file. The others show "…" and get their result when Excel opens the file. Array
  formulas are locked. No new rows between others, sheets or charts. Frozen rows and columns stay in place (XLSX). At most 200 000 rows
  and 2000 columns are shown; the rest stays in the file.

Speed rules: file reading, decoding and text search run in an isolate; lists build only what is on the screen; photos
are decoded to at most 4096 px, and a picture with too many pixels for the memory gets a small copy first
(`LargePictures.kt`); sharing does not copy the file.

```
lib/
├── app/                    theme and MaterialApp
├── shared/                 search bar, lists, zoom, sharing, saving, pdf_file.dart (PDFium)
└── features/
    ├── archive/            ZIP, RAR, 7Z, ISO and others as folders
    ├── book/               EPUB and FB2 as HTML chapters in a web view without scripts
    ├── certificate/        PFX and CER
    ├── editing/            what all editors share: edit bar, field, undo, saving a copy
    ├── look/               look.dart knows the seasons and the holidays; the splash and the icon follow it
    ├── file_manager/       home and folder screens; FolderStore is the interface,
    │                       SafFolderStore the Android implementation, IosFolderStore the one of iOS
    ├── media/              video and sound
    ├── markdown/           markdown_reader.dart makes a flat list of blocks, markdown_view.dart shows it
    ├── office/             DOCX and PPTX (paragraph_text.dart changes the text), xlsx/ the sheets,
    │                       old/ DOC, XLS and PPT, open/ RTF, ODT, ODS and ODP
    ├── pdf_markup/         marker, pen, signature; pdf_writer.dart writes them
    ├── pdf_text/           page_text.dart finds the lines, line_writer.dart changes them
    └── viewer/             viewer_screen.dart picks the viewer; one widget per format
```

## Languages

Uzbek, Russian and English. The app follows the device until a language is chosen in the
settings. The texts are in `lib/l10n/app_*.arb`; `flutter gen-l10n` makes the Dart code, and
widgets read them with `context.l10n`. A new text needs all three languages, or the test fails.

## Saving never loses a file

- A file on the device is written under another name first and then takes the place of the original; a document of
  another app is kept as a copy until the new one is whole (`FileSaving.kt`, `FileSaving.swift`). After an error the original is as it was
  and the edited copy is in the recent files.
- Replacing asks once more when another app has changed the original, and is not offered when the original is gone or
  the PDF has an electronic signature.
- What is typed counts without "Done": another cell, saving and leaving take it into account (`EditDraft`).
- A copy or a move that fails or is stopped leaves nothing under the final name.

## iPhone and iPad

The viewers and editors are the same code. `ios/Runner` answers the same channels as the Kotlin side: opening from other
apps, saving, sharing, large pictures, folders. What is different there:

- iOS shows no whole storage. The home screen has the folder of the app (Files → On My iPhone → Doc Viewer) and folders
  the user picks, also from iCloud Drive (`PickedFolders.swift` keeps their bookmarks).
- iOS has no internet permission to leave out, so `WebPages.swift` blocks everything an HTML page or a book tries to load.
  New web views must call `cutOff()` before they load anything.
- An update moves the files of the app to another path; `app_folder.dart` corrects the paths kept in lists.
- One icon for the whole year: iOS shows a message each time an app changes it.
- Archives are read with the libarchive of iOS (`ArchiveReader.swift`). It cannot open RAR and 7Z with a password.
- Text from pictures is read with Vision (`PictureReader.swift`), not Tesseract. It knows Uzbek in Latin letters, Russian
  and English; in Uzbek Cyrillic it writes ў қ ғ ҳ as у к г х.
- Films play only in the formats of iOS (MP4, MOV; no MKV, WEBM, AVI).
  Measured on an iPhone 15 Pro Max: 4K at 60 and 120 fps and 8K at 30 are smooth, 8K at 60 is not.

For an own iPhone without the App Store: open `ios/Runner.xcworkspace` in Xcode, choose your name under Runner → Signing &
Capabilities, then `flutter run --release`. With a free Apple ID the app works for 7 days until it is installed again.

## Films with wrong times

Some sites take only 30 pictures a second, so films of 60 are sent there with all times doubled: the picture runs at half
its speed and leaves its sound behind. `film_speed.dart` compares the length of the sound with its times and, when the film
is 2 to 4 times too slow, plays a copy with corrected times. Nothing is encoded again and the file itself stays as it is.

## Films too heavy for the device

Some devices refuse a film before it begins: the Galaxy Tab S9 FE takes 4K only up to about 30 pictures a second. When a film
of 60 is refused, `film_weight.dart` makes a copy without the pictures that no other one is built on, about every second
one. The rest stay as they are, so this takes less than a second for a short film. Films without such pictures cannot be helped
this way.

## Text from pictures

`lib/features/found_text` and `TextRecognition.kt` read the text of a picture or a scanned PDF
page with Tesseract (Apache 2.0), without the network. The languages are in
`android/app/src/main/assets/tessdata` (from `tessdata_fast`): Uzbek in both scripts, Russian and
English. The picture is straightened first and read once more upside down when the result is unsure.
The place of each word comes back with its text, so `PictureView` can select text on the picture.

## Logo, splash and icon

Nine logos: four seasons, New Year, 8 March, Navruz, both hayits and Independence Day.
`design/logo/logo.py` draws them all (`python3 design/logo/logo.py`, needs Chrome and Pillow);
the days are in `lib/features/look/look.dart`. The hayits are calculated, so they can be a day
off from the announced date. The launcher gets the new icon when the user leaves the app.

```bash
flutter test
flutter run
flutter build apk --release --target-platform android-arm64   # 51 MB, for current phones
flutter build ios --release --no-codesign                     # only checks that it builds
```

## License

The code of this app is under the [MIT License](LICENSE). Parts made by others keep their own licenses, among them:

- Liberation fonts: SIL Open Font License ([OFL.txt](assets/fonts/OFL.txt)).
- Tesseract and its language files, Apache Commons Compress: Apache License 2.0.
- junrar: UnRAR License. It may be used to open RAR files, but not to make a program that creates them.
