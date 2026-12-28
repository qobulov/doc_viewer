import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

/// Light, dark, or as Android is set. Kept in a small file.
class ThemeSetting extends ValueNotifier<ThemeMode> {
  ThemeSetting({this._directory}) : super(ThemeMode.system);

  /// Null in tests: nothing is kept.
  final Future<Directory> Function()? _directory;

  /// Reads the choice before the first frame, so that nothing flashes.
  static Future<ThemeSetting> load() async {
    final setting = ThemeSetting(directory: getApplicationSupportDirectory);
    try {
      final name = await (await setting._file())!.readAsString();
      setting.value = ThemeMode.values.byName(name);
    } on Object {
      // The first start, or a damaged file.
    }
    return setting;
  }

  Future<File?> _file() async {
    final directory = await _directory?.call();
    return directory == null ? null : File('${directory.path}/theme');
  }

  Future<void> choose(ThemeMode mode) async {
    value = mode;
    await (await _file())?.writeAsString(mode.name);
  }
}

/// Passes the setting to the page that changes it.
class ThemeSettingScope extends InheritedNotifier<ThemeSetting> {
  const ThemeSettingScope({
    super.key,
    required ThemeSetting setting,
    required super.child,
  }) : super(notifier: setting);

  static ThemeSetting of(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<ThemeSettingScope>()!
      .notifier!;
}
