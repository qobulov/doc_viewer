import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/language_setting.dart';
import '../../app/theme_setting.dart';
import '../../l10n/l10n.dart';
import '../../shared/platform.dart';
import '../file_manager/folder_store.dart';
import '../file_manager/local_file.dart';
import '../file_manager/recent_files.dart';
import '../pdf_markup/signature.dart';
import 'app_info.dart';

/// Each in its own language: a wrong choice must be easy to undo.
const _languages = [
  (Locale('uz'), 'Oʻzbekcha'),
  (Locale('ru'), 'Русский'),
  (Locale('en'), 'English'),
];

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.folders,
    required this.recent,
    this.signatures = const SignatureStore(),
  });

  final FolderStore folders;
  final RecentFiles recent;
  final SignatureStore signatures;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage>
    with WidgetsBindingObserver {
  static const _maxWidth = 680.0;

  DeviceFolders _device = (folders: const [], canAsk: false);
  List<LocalFile> _recent = const [];
  bool _hasSignature = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// The user may come back from the settings of Android.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() => Future.wait([
    _show(widget.folders.deviceFolders, (device) => _device = device),
    _show(widget.recent.all, (files) => _recent = files),
    _show(widget.signatures.load, (found) => _hasSignature = found != null),
  ]);

  /// What cannot be read is shown as missing.
  Future<void> _show<T>(
    Future<T> Function() read,
    void Function(T value) keep,
  ) async {
    try {
      final value = await read();
      if (mounted) setState(() => keep(value));
    } catch (_) {
      // The other settings still work.
    }
  }

  Future<void> _askForAccess() => _run(
    widget.folders.askForDevice,
    failed: (l10n) => l10n.cannotOpenSettings,
  );

  Future<void> _clearRecent() async {
    final l10n = context.l10n;
    final isSure = await _confirm(
      title: l10n.clearRecentTitle,
      detail: l10n.clearRecentDetail,
      action: l10n.clear,
    );
    if (isSure) await _run(widget.recent.clear);
  }

  Future<void> _deleteSignature() async {
    final l10n = context.l10n;
    final isSure = await _confirm(
      title: l10n.deleteSignatureTitle,
      detail: l10n.deleteSignatureDetail,
      action: l10n.delete,
    );
    if (isSure) await _run(widget.signatures.delete);
  }

  Future<void> _run(Future<void> Function() change, {Localized? failed}) async {
    try {
      await change();
    } catch (_) {
      if (!mounted) return;
      final message = failed?.call(context.l10n) ?? context.l10n.notDone;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
    await _load();
  }

  Future<bool> _confirm({
    required String title,
    required String detail,
    required String action,
  }) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(detail),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(context.l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.l10n.settings)),
    body: SafeArea(
      bottom: false,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final side = max(16.0, (constraints.maxWidth - _maxWidth) / 2);
          return ListView(
            padding: EdgeInsets.fromLTRB(side, 0, side, 32),
            children: _groups(context),
          );
        },
      ),
    ),
  );

  List<Widget> _groups(BuildContext context) {
    final l10n = context.l10n;
    final theme = ThemeSettingScope.of(context);
    final language = LanguageSettingScope.of(context);
    return [
      _Group(
        title: l10n.appearance,
        children: [
          _ChoiceTile(
            icon: Icons.palette_rounded,
            title: l10n.theme,
            choices: [
              (ThemeMode.light, l10n.themeDay),
              (ThemeMode.dark, l10n.themeNight),
              (ThemeMode.system, l10n.asOnDevice),
            ],
            selected: theme.value,
            onChosen: theme.choose,
          ),
          _ChoiceTile(
            icon: Icons.translate_rounded,
            title: l10n.language,
            choices: [..._languages, (null, l10n.asOnDevice)],
            selected: language.value,
            onChosen: language.choose,
          ),
        ],
      ),
      _Group(
        title: l10n.files,
        children: [
          // Old versions of Android have no such access, and iOS has none.
          if (!isIos && (_device.canAsk || _device.folders.isNotEmpty))
            ListTile(
              leading: const Icon(Icons.folder_open_rounded),
              title: Text(l10n.allFilesAccess),
              subtitle: Text(
                _device.canAsk ? l10n.accessIsOff : l10n.accessIsOn,
              ),
              onTap: _askForAccess,
            ),
          ListTile(
            leading: const Icon(Icons.history_rounded),
            title: Text(l10n.clearRecent),
            subtitle: Text(_recentLabel(l10n)),
            enabled: _recent.isNotEmpty,
            onTap: _clearRecent,
          ),
          ListTile(
            leading: const Icon(Icons.draw_rounded),
            title: Text(l10n.savedSignature),
            subtitle: Text(
              _hasSignature ? l10n.signatureDelete : l10n.signatureNone,
            ),
            enabled: _hasSignature,
            onTap: _deleteSignature,
          ),
        ],
      ),
      _Group(
        title: l10n.aboutApp,
        children: [
          ListTile(
            leading: const Icon(Icons.wifi_off_rounded),
            title: Text(l10n.worksOffline),
            subtitle: Text(l10n.worksOfflineDetail),
          ),
          ListTile(
            leading: const Icon(Icons.person_rounded),
            title: Text(l10n.author),
            subtitle: const Text(author),
          ),
          ListTile(
            leading: const Icon(Icons.info_rounded),
            title: Text(l10n.version),
            subtitle: const Text('$appName $appVersion'),
          ),
        ],
      ),
    ];
  }

  String _recentLabel(AppLocalizations l10n) {
    if (_recent.isEmpty) return l10n.recentIsEmpty;
    final bytes = _recent.fold(0, (sum, file) => sum + file.size);
    return '${l10n.fileCount(_recent.length)} · ${formatSize(bytes)}';
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
          child: Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.primary,
            ),
          ),
        ),
        Material(
          color: theme.colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: Column(children: children),
        ),
      ],
    );
  }
}

/// Shows what is chosen; a tap opens the other choices.
class _ChoiceTile<T> extends StatelessWidget {
  const _ChoiceTile({
    required this.icon,
    required this.title,
    required this.choices,
    required this.selected,
    required this.onChosen,
  });

  final IconData icon;
  final String title;
  final List<(T, String)> choices;
  final T selected;
  final ValueChanged<T> onChosen;

  Future<void> _choose(BuildContext context) async {
    // In a record, because the language of the device is null.
    final chosen = await showDialog<(T,)>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(title),
        children: [
          for (final (value, label) in choices)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              title: Text(label),
              selected: value == selected,
              trailing: value == selected
                  ? const Icon(Icons.check_rounded)
                  : null,
              onTap: () => Navigator.pop(context, (value,)),
            ),
        ],
      ),
    );
    if (chosen case (final value,)) onChosen(value);
  }

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon),
    title: Text(title),
    subtitle: Text(choices.firstWhere((choice) => choice.$1 == selected).$2),
    trailing: const Icon(Icons.unfold_more_rounded),
    onTap: () => _choose(context),
  );
}
