import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import 'app_icons.dart';
import 'platform.dart';

/// Menus, questions and bars as each system draws them.

double get barHeight =>
    isIos ? kMinInteractiveDimensionCupertino : kToolbarHeight;

// --- Menus ---

class MenuAction {
  const MenuAction(
    this.label,
    this.onTap, {
    this.icon,
    this.iosIcon,
    this.mark,
    this.isChecked = false,
    this.isDestructive = false,
    this.startsGroup = false,
  });

  final String label;

  /// Null when it cannot be used now.
  final VoidCallback? onTap;
  final IconData? icon;

  /// Menus on iOS have an icon at every line.
  final IconData? iosIcon;

  /// At the end of the line, for example the order of sorting.
  final IconData? mark;
  final bool isChecked;
  final bool isDestructive;

  /// A line stands above it on iOS.
  final bool startsGroup;
}

/// A button that opens a menu.
class AppMenu extends StatelessWidget {
  const AppMenu({
    super.key,
    required this.tooltip,
    required this.actions,
    this.icon,
    this.child,
  });

  final String tooltip;
  final List<MenuAction> actions;

  /// The three dots when it is null.
  final IconData? icon;

  /// Takes the place of the icon.
  final Widget? child;

  @override
  Widget build(BuildContext context) => isIos ? _ios() : _material();

  Widget _material() => PopupMenuButton<void>(
    tooltip: tooltip,
    icon: icon == null || child != null ? null : Icon(icon),
    itemBuilder: (_) => [
      for (final action in actions)
        PopupMenuItem(
          enabled: action.onTap != null,
          onTap: action.onTap,
          child: _materialLine(action),
        ),
    ],
    child: child,
  );

  static Widget _materialLine(MenuAction action) {
    final label = Text(action.label);
    if (action.icon case final icon?) {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon),
        title: label,
      );
    }
    return action.mark == null
        ? label
        : Row(
            children: [
              Expanded(child: label),
              Icon(action.mark, size: 18),
            ],
          );
  }

  Widget _ios() => CupertinoMenuAnchor(
    menuChildren: [
      for (final action in actions) ...[
        if (action.startsGroup) const CupertinoMenuDivider(),
        CupertinoMenuItem(
          onPressed: action.onTap,
          isDestructiveAction: action.isDestructive,
          leading: action.isChecked
              ? const Icon(CupertinoIcons.checkmark_alt, size: 18)
              : null,
          trailing: switch (action.mark ?? action.iosIcon ?? action.icon) {
            null => null,
            final icon => Icon(icon, size: 20),
          },
          child: Text(action.label),
        ),
      ],
    ],
    builder: (context, menu, _) {
      void toggle() => menu.isOpen ? menu.close() : menu.open();
      return child == null
          ? IconButton(
              tooltip: tooltip,
              onPressed: toggle,
              icon: Icon(icon ?? AppIcons.more),
            )
          : Semantics(
              button: true,
              label: tooltip,
              child: InkWell(onTap: toggle, child: child),
            );
    },
  );
}

// --- Questions ---

/// Whether the user agrees to something that cannot be undone.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String detail,
  required String yes,
  String? no,
  bool isNoStrong = false,
}) async {
  final isYes = await showAdaptiveDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (context) {
      void answer(bool isYes) => Navigator.pop(context, isYes);
      final refusal = no ?? context.l10n.cancel;
      if (isIos) {
        return CupertinoAlertDialog(
          title: Text(title),
          content: Text(detail),
          actions: [
            CupertinoDialogAction(
              isDefaultAction: true,
              onPressed: () => answer(false),
              child: Text(refusal),
            ),
            CupertinoDialogAction(
              isDestructiveAction: true,
              onPressed: () => answer(true),
              child: Text(yes),
            ),
          ],
        );
      }
      return AlertDialog(
        title: Text(title),
        content: Text(detail),
        actions: [
          TextButton(
            onPressed: () => answer(isNoStrong),
            child: Text(isNoStrong ? yes : refusal),
          ),
          FilledButton(
            onPressed: () => answer(!isNoStrong),
            child: Text(isNoStrong ? refusal : yes),
          ),
        ],
      );
    },
  );
  return isYes ?? false;
}

/// Asks for one line of text.
class InputDialog extends StatelessWidget {
  const InputDialog({
    super.key,
    required this.title,
    required this.action,
    required this.controller,
    required this.onSubmit,
    this.label,
    this.problem,
    this.keyboardType,
    this.obscureText = false,
  });

  final String title;
  final String action;
  final TextEditingController controller;
  final VoidCallback onSubmit;
  final String? label;

  /// Why the text cannot be used.
  final String? problem;
  final TextInputType? keyboardType;
  final bool obscureText;

  @override
  Widget build(BuildContext context) =>
      isIos ? _ios(context) : _material(context);

  Widget _material(BuildContext context) => AlertDialog(
    title: Text(title),
    content: TextField(
      controller: controller,
      autofocus: true,
      obscureText: obscureText,
      keyboardType: keyboardType,
      decoration: InputDecoration(
        labelText: label,
        errorText: problem,
        errorMaxLines: 2,
      ),
      onSubmitted: (_) => onSubmit(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.l10n.cancel),
      ),
      FilledButton(onPressed: onSubmit, child: Text(action)),
    ],
  );

  Widget _ios(BuildContext context) => CupertinoAlertDialog(
    title: Text(title),
    content: Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CupertinoTextField(
            controller: controller,
            autofocus: true,
            obscureText: obscureText,
            keyboardType: keyboardType,
            placeholder: label,
            clearButtonMode: OverlayVisibilityMode.editing,
            padding: const EdgeInsets.all(9),
            onSubmitted: (_) => onSubmit(),
          ),
          if (problem case final problem?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                problem,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
    ),
    actions: [
      CupertinoDialogAction(
        onPressed: () => Navigator.pop(context),
        child: Text(context.l10n.cancel),
      ),
      CupertinoDialogAction(
        isDefaultAction: true,
        onPressed: onSubmit,
        child: Text(action),
      ),
    ],
  );
}

// --- Bars ---

/// The button that ends the work of a page, at the end of its bar.
class BarButton extends StatelessWidget {
  const BarButton({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => isIos
      ? TextButton(onPressed: onPressed, child: Text(label))
      : FilledButton(onPressed: onPressed, child: Text(label));
}

/// The buttons at the bottom of a page on iOS, near the thumb.
class BottomToolbar extends StatelessWidget {
  const BottomToolbar({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surface,
      shape: Border(top: BorderSide(color: colors.outlineVariant, width: 0.5)),
      child: SafeArea(
        top: false,
        child: IconTheme.merge(
          data: IconThemeData(color: colors.primary),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            child: Row(
              mainAxisAlignment: children.length == 1
                  ? MainAxisAlignment.start
                  : MainAxisAlignment.spaceBetween,
              children: children,
            ),
          ),
        ),
      ),
    );
  }
}
