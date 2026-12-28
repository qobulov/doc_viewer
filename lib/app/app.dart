import 'package:flutter/material.dart';

import '../features/file_manager/device_file_picker.dart';
import '../features/file_manager/favorites.dart';
import '../features/file_manager/folder_store.dart';
import '../features/file_manager/home_screen.dart';
import '../features/file_manager/incoming_files.dart';
import '../features/file_manager/recent_files.dart';
import '../features/look/splash.dart';
import '../features/settings/app_info.dart';
import '../l10n/l10n.dart';
import '../shared/panes.dart';
import 'language_setting.dart';
import 'theme.dart';
import 'theme_setting.dart';

class DocumentViewerApp extends StatefulWidget {
  const DocumentViewerApp({
    super.key,
    required this.pickFile,
    required this.folders,
    required this.incoming,
    required this.recent,
    this.theme,
    this.language,
    this.favorites,
    this.splash,
  });

  final FilePick pickFile;
  final FolderStore folders;
  final IncomingFiles incoming;
  final RecentFiles recent;

  /// Not kept after a restart when it is null.
  final ThemeSetting? theme;

  /// Not kept after a restart when it is null.
  final LanguageSetting? language;

  /// Not kept after a restart when it is null.
  final Favorites? favorites;

  /// Null when the app starts with a file.
  final Splash? splash;

  @override
  State<DocumentViewerApp> createState() => _DocumentViewerAppState();
}

class _DocumentViewerAppState extends State<DocumentViewerApp> {
  late final _theme = widget.theme ?? ThemeSetting();
  late final _language = widget.language ?? LanguageSetting();
  late final _favorites = widget.favorites ?? Favorites();

  @override
  Widget build(BuildContext context) => ThemeSettingScope(
    setting: _theme,
    child: LanguageSettingScope(
      setting: _language,
      child: FavoritesScope(
        favorites: _favorites,
        child: ListenableBuilder(
          listenable: Listenable.merge([_theme, _language]),
          builder: (context, _) => MaterialApp(
            debugShowCheckedModeBanner: false,
            title: appName,
            theme: appTheme(Brightness.light),
            darkTheme: appTheme(Brightness.dark),
            themeMode: _theme.value,
            locale: _language.value,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            builder: (_, child) =>
                SplashGate(splash: widget.splash, child: child!),
            home: Panes(
              files: HomeScreen(
                pickFile: widget.pickFile,
                folders: widget.folders,
                incoming: widget.incoming,
                recent: widget.recent,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
