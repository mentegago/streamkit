import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import 'streamkit_theme.dart';

/// Form fields save to the caller's draft. Enter and the primary button
/// share one validation path. Only the validated result leaves the dialog.
class EditDialog<T> extends StatefulWidget {
  const EditDialog({
    super.key,
    required this.title,
    required this.action,
    required this.fields,
    required this.result,
  });

  final Widget title;
  final String action;
  final Widget Function(VoidCallback submit) fields;
  final T Function() result;

  @override
  State<EditDialog<T>> createState() => _EditDialogState<T>();
}

class _EditDialogState<T> extends State<EditDialog<T>> {
  final _form = GlobalKey<FormState>();

  void _submit() {
    if (!_form.currentState!.validate()) return;
    _form.currentState!.save();
    Navigator.pop(context, widget.result());
  }

  @override
  Widget build(BuildContext context) => _ActionDialog(
    title: widget.title,
    body: Form(key: _form, child: widget.fields(_submit)),
    action: widget.action,
    onConfirm: _submit,
  );
}

Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String description,
  required String action,
  bool destructive = false,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => _ActionDialog(
        title: Text(title),
        body: Text(description),
        action: action,
        destructive: destructive,
        onConfirm: () => Navigator.pop(context, true),
      ),
    ) ??
    false;

/// Editors and confirmations share the same sizing, action order and dismissal.
class _ActionDialog extends StatelessWidget {
  const _ActionDialog({
    required this.title,
    required this.body,
    required this.action,
    required this.onConfirm,
    this.destructive = false,
  });

  final Widget title;
  final Widget body;
  final String action;
  final VoidCallback onConfirm;
  final bool destructive;

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: title,
    content: SizedBox(width: 380, child: body),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l10n.cancel)),
      FilledButton(
        style: destructive
            ? FilledButton.styleFrom(
                backgroundColor: context.colors.error,
                foregroundColor: context.colors.onError,
              )
            : null,
        onPressed: onConfirm,
        child: Text(action),
      ),
    ],
  );
}
