import 'package:flutter/material.dart';

import 'app/app.dart';
import 'app/language_setting.dart';
import 'app/theme_setting.dart';
import 'features/file_manager/device_file_picker.dart';
import 'features/file_manager/favorites.dart';
import 'features/file_manager/incoming_files.dart';
import 'features/file_manager/ios_folder_store.dart';
import 'features/file_manager/recent_files.dart';
import 'features/file_manager/saf_folder_store.dart';
import 'features/look/app_icon.dart';
import 'features/look/splash.dart';
import 'shared/kept_values.dart';
import 'shared/platform.dart';
import 'shared/temporary_files.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  AppIcon.keepUpToDate();
  await clearTemporaryFiles();
  await KeptValues.load();
  runApp(
    DocumentViewerApp(
      theme: await ThemeSetting.load(),
      language: await LanguageSetting.load(),
      favorites: await Favorites.load(),
      splash: await AppIcon.hasFile()
          ? null
          : await Splash.load(DateTime.now()),
      pickFile: pickDeviceFile,
      folders: isIos ? IosFolderStore() : SafFolderStore(),
      incoming: IncomingFiles(),
      recent: RecentFiles(),
    ),
  );
}
