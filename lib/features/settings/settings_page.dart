import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../app/language_setting.dart';
import '../../app/theme.dart';
import '../../app/theme_setting.dart';
import '../../l10n/l10n.dart';
import '../../shared/adaptive.dart';
import '../../shared/app_icons.dart';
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
    final isSure = await confirm(
      context,
      title: l10n.clearRecentTitle,
      detail: l10n.clearRecentDetail,
      yes: l10n.clear,
    );
    if (isSure) await _run(widget.recent.clear);
  }

  Future<void> _deleteSignature() async {
    final l10n = context.l10n;
    final isSure = await confirm(
      context,
      title: l10n.deleteSignatureTitle,
      detail: l10n.deleteSignatureDetail,
      yes: l10n.delete,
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

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _background(context),
    appBar: AppBar(
      title: Text(context.l10n.settings),
      backgroundColor: _background(context),
    ),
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

  static Color? _background(BuildContext context) =>
      isIos ? Theme.of(context).colorScheme.groupedPage : null;

  List<Widget> _groups(BuildContext context) {
    final l10n = context.l10n;
    final theme = ThemeSettingScope.of(context);
    final language = LanguageSettingScope.of(context);
    return [
      _Group(
        title: l10n.appearance,
        children: [
          _ChoiceTile(
            icon: AppIcons.palette,
            iosColor: const Color(0xFF6B62B8),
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
            icon: AppIcons.translate,
            iosColor: const Color(0xFF2F78B7),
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
            _Row(
              icon: AppIcons.folderOpen,
              title: l10n.allFilesAccess,
              detail: _device.canAsk ? l10n.accessIsOff : l10n.accessIsOn,
              onTap: _askForAccess,
            ),
          _Row(
            icon: AppIcons.history,
            iosColor: const Color(0xFFC8762F),
            title: l10n.clearRecent,
            detail: _recentLabel(l10n),
            enabled: _recent.isNotEmpty,
            onTap: _clearRecent,
          ),
          _Row(
            icon: AppIcons.sign,
            iosColor: const Color(0xFF3F8F5F),
            title: l10n.savedSignature,
            detail: _hasSignature ? l10n.signatureDelete : l10n.signatureNone,
            enabled: _hasSignature,
            onTap: _deleteSignature,
          ),
        ],
      ),
      _Group(
        title: l10n.aboutApp,
        children: [
          _Row(
            icon: AppIcons.wifiOff,
            iosColor: const Color(0xFF2F6F73),
            title: l10n.worksOffline,
            detail: l10n.worksOfflineDetail,
          ),
          _Row(
            icon: AppIcons.person,
            iosColor: const Color(0xFF9A5B7B),
            title: l10n.author,
            detail: author,
          ),
          _Row(
            icon: AppIcons.info,
            title: l10n.version,
            detail: '$appName $appVersion',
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
    final colors = theme.colorScheme;
    if (isIos) {
      return CupertinoListSection.insetGrouped(
        margin: EdgeInsets.zero,
        backgroundColor: Colors.transparent,
        separatorColor: colors.outlineVariant,
        additionalDividerMargin: 30,
        decoration: BoxDecoration(
          color: colors.groupedCard,
          borderRadius: BorderRadius.circular(12),
        ),
        header: Text(
          title,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        children: children,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
          child: Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(color: colors.primary),
          ),
        ),
        Material(
          color: colors.surfaceContainer,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: Column(children: children),
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.title,
    required this.detail,
    this.iosColor = const Color(0xFF7A8285),
    this.trailing,
    this.enabled = true,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String detail;

  /// Behind the icon on iOS.
  final Color iosColor;
  final Widget? trailing;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => isIos
      ? _ios(context)
      : ListTile(
          leading: Icon(icon),
          title: Text(title),
          subtitle: Text(detail),
          trailing: trailing,
          enabled: enabled,
          onTap: onTap,
        );

  Widget _ios(BuildContext context) {
    final theme = Theme.of(context);
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: CupertinoListTile.notched(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        leading: DecoratedBox(
          decoration: BoxDecoration(
            color: iosColor,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Center(child: Icon(icon, size: 18, color: Colors.white)),
        ),
        title: Text(title, style: theme.textTheme.bodyLarge),
        subtitle: Text(
          detail,
          maxLines: 2,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        trailing: trailing,
        backgroundColorActivated: theme.highlightColor,
        onTap: enabled ? onTap : null,
      ),
    );
  }
}

/// Shows what is chosen; a tap opens the other choices.
class _ChoiceTile<T> extends StatelessWidget {
  const _ChoiceTile({
    required this.icon,
    required this.iosColor,
    required this.title,
    required this.choices,
    required this.selected,
    required this.onChosen,
  });

  final IconData icon;
  final Color iosColor;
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
              trailing: value == selected ? Icon(AppIcons.check) : null,
              onTap: () => Navigator.pop(context, (value,)),
            ),
        ],
      ),
    );
    if (chosen case (final value,)) onChosen(value);
  }

  @override
  Widget build(BuildContext context) => isIos
      ? AppMenu(
          tooltip: title,
          actions: [
            for (final (value, label) in choices)
              MenuAction(
                label,
                () => onChosen(value),
                isChecked: value == selected,
              ),
          ],
          child: _row(),
        )
      : _row(onTap: () => _choose(context));

  Widget _row({VoidCallback? onTap}) => _Row(
    icon: icon,
    iosColor: iosColor,
    title: title,
    detail: choices.firstWhere((choice) => choice.$1 == selected).$2,
    trailing: Icon(AppIcons.choices, size: isIos ? 16 : null),
    onTap: onTap,
  );
}
