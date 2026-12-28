import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../l10n/l10n.dart';

/// The language of the app; null is the one of Android. Kept in a small file.
class LanguageSetting extends ValueNotifier<Locale?> {
  LanguageSetting({this._directory}) : super(null);

  /// Null in tests: nothing is kept.
  final Future<Directory> Function()? _directory;

  /// Reads the choice before the first frame, so that nothing flashes.
  static Future<LanguageSetting> load() async {
    final setting = LanguageSetting(directory: getApplicationSupportDirectory);
    try {
      final code = await (await setting._file())!.readAsString();
      setting.value = AppLocalizations.supportedLocales
          .where((locale) => locale.languageCode == code)
          .firstOrNull;
    } on Object {
      // The first start.
    }
    return setting;
  }

  Future<File?> _file() async {
    final directory = await _directory?.call();
    return directory == null ? null : File('${directory.path}/language');
  }

  Future<void> choose(Locale? locale) async {
    value = locale;
    await (await _file())?.writeAsString(locale?.languageCode ?? '');
  }
}

/// Passes the setting to the page that changes it.
class LanguageSettingScope extends InheritedNotifier<LanguageSetting> {
  const LanguageSettingScope({
    super.key,
    required LanguageSetting setting,
    required super.child,
  }) : super(notifier: setting);

  static LanguageSetting of(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<LanguageSettingScope>()!
      .notifier!;
}
