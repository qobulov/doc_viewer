import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../shared/adaptive.dart';

/// A page between 1 and [pageCount]; null when cancelled.
Future<int?> askPageNumber(BuildContext context, int pageCount) async {
  final text = await showAdaptiveDialog<String>(
    context: context,
    builder: (_) => _InputDialog(
      title: context.l10n.goToPage,
      label: '1 – $pageCount',
      action: context.l10n.go,
      keyboardType: TextInputType.number,
    ),
  );
  return int.tryParse(text ?? '')?.clamp(1, pageCount);
}

/// Null when cancelled.
Future<String?> askPassword(BuildContext context, {required String title}) =>
    showAdaptiveDialog<String>(
      context: context,
      builder: (_) => _InputDialog(
        title: title,
        label: context.l10n.password,
        action: context.l10n.open,
        obscureText: true,
      ),
    );

class _InputDialog extends StatefulWidget {
  const _InputDialog({
    required this.title,
    required this.label,
    required this.action,
    this.keyboardType,
    this.obscureText = false,
  });

  final String title;
  final String label;
  final String action;
  final TextInputType? keyboardType;
  final bool obscureText;

  @override
  State<_InputDialog> createState() => _InputDialogState();
}

class _InputDialogState extends State<_InputDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() => Navigator.pop(context, _controller.text);

  @override
  Widget build(BuildContext context) => InputDialog(
    title: widget.title,
    label: widget.label,
    action: widget.action,
    controller: _controller,
    keyboardType: widget.keyboardType,
    obscureText: widget.obscureText,
    onSubmit: _submit,
  );
}
