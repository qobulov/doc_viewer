import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../shared/app_icons.dart';
import 'markup_session.dart';

class MarkupToolbar extends StatelessWidget {
  const MarkupToolbar({super.key, required this.session, required this.onSign});

  final MarkupSession session;
  final VoidCallback onSign;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: ListenableBuilder(
            listenable: session,
            builder: (context, _) => Row(
              children: [..._tools(context.l10n), ..._colors(context.l10n)],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _tools(AppLocalizations l10n) {
    final isSigning = session.placed != null;
    return [
      _ToolButton(
        icon: AppIcons.marker,
        label: l10n.marker,
        isSelected: !isSigning && session.tool == MarkupTool.marker,
        onTap: () => session.selectTool(MarkupTool.marker),
      ),
      _ToolButton(
        icon: AppIcons.edit,
        label: l10n.pen,
        isSelected: !isSigning && session.tool == MarkupTool.pen,
        onTap: () => session.selectTool(MarkupTool.pen),
      ),
      _ToolButton(
        icon: AppIcons.sign,
        label: l10n.sign,
        isSelected: isSigning,
        onTap: onSign,
      ),
    ];
  }

  List<Widget> _colors(AppLocalizations l10n) => [
    for (final (index, color) in session.tool.colors.indexed)
      _ColorButton(
        color: color,
        label: l10n.colorNumber(index + 1),
        isSelected: color == session.color,
        onTap: () => session.selectColor(color),
      ),
  ];
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = isSelected ? colors.onSecondaryContainer : colors.onSurface;
    return Expanded(
      child: Semantics(
        button: true,
        selected: isSelected,
        child: Material(
          color: isSelected ? colors.secondaryContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: color),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: color),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ColorButton extends StatelessWidget {
  const _ColorButton({
    required this.color,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final Color color;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: isSelected,
      label: label,
      child: InkResponse(
        onTap: onTap,
        radius: 24,
        child: SizedBox(
          width: 44,
          height: 48,
          child: Center(
            child: Container(
              width: 30,
              height: 30,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected ? colors.primary : colors.outlineVariant,
                  width: isSelected ? 3 : 1,
                ),
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(shape: BoxShape.circle, color: color),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
