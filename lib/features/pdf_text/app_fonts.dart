import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

Future<String>? _folder;

/// The fonts of the app as files, which PDFium can read in its own isolate.
Future<String> appFontFolder() => _folder ??= _copy();

Future<String> _copy() async {
  try {
    final support = await getApplicationSupportDirectory();
    final folder = await Directory('${support.path}/fonts')
        .create(recursive: true);
    final assets = await AssetManifest.loadFromAssetBundle(rootBundle);
    for (final asset in assets.listAssets()) {
      if (!asset.startsWith('assets/fonts/') || !asset.endsWith('.ttf')) {
        continue;
      }
      final data = await rootBundle.load(asset);
      final file = File('${folder.path}/${asset.split('/').last}');
      if (await file.exists() && await file.length() == data.lengthInBytes) {
        continue;
      }
      await file.writeAsBytes(Uint8List.sublistView(data));
    }
    return folder.path;
  } catch (_) {
    _folder = null; // To try again the next time.
    rethrow;
  }
}
