import 'package:flutter/material.dart';

import 'panels.dart';
import 'streamkit_theme.dart';

/// One decision at a time, with each whole row acting as a button.
class SetupChoices extends StatelessWidget {
  const SetupChoices({super.key, required this.title, required this.options});

  final String title;
  final List<SetupOption> options;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Semantics(
        header: true,
        child: Text(
          title,
          textAlign: TextAlign.center,
          style: context.type.titleLarge!.copyWith(fontSize: 26),
        ),
      ),
      const SizedBox(height: 20),
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 472),
        child: Panel.list(children: options),
      ),
    ],
  );
}

class SetupOption extends StatelessWidget {
  const SetupOption({
    super.key,
    required this.leading,
    required this.title,
    required this.onPressed,
    this.hint,
    this.locale,
    this.accent,
    this.autofocus = false,
  });

  final Widget leading;
  final String title;
  final VoidCallback onPressed;
  final String? hint;
  final Locale? locale;
  final Color? accent;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      onTap: onPressed,
      autofocus: autofocus,
      focusColor: (accent ?? context.colors.primary).withValues(alpha: 0.15),
      hoverColor: (accent ?? context.colors.primary).withValues(alpha: 0.08),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 16),
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 16,
                children: [
                  Text(
                    title,
                    locale: locale,
                    style: context.type.titleMedium!.copyWith(fontSize: 18),
                  ),
                  if (hint case final text?) Text(text, style: context.caption),
                ],
              ),
            ),
            const SizedBox(width: 12),
            const Icon(Icons.arrow_forward_rounded, size: 18),
          ],
        ),
      ),
    ),
  );
}
