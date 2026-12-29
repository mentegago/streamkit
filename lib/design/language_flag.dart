import 'package:flag/flag_enum.dart';
import 'package:flag/flag_widget.dart';
import 'package:flutter/material.dart';

import 'streamkit_theme.dart';

export 'package:flag/flag_enum.dart' show FlagsCode;

/// A decorative flag next to the language's text label.
class LanguageFlag extends StatelessWidget {
  const LanguageFlag(this.flag, {super.key, this.width = 22});

  final FlagsCode flag;
  final double width;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(3),
        border: Border.all(
          color: context.colors.onSurface.withValues(alpha: 0.16),
          width: 0.75,
        ),
      ),
      child: Flag.fromCode(flag, width: width, height: width * 0.75, borderRadius: 3),
    ),
  );
}
