import 'package:flutter/material.dart';

import '../../design/language_flag.dart';
import '../../models/enums/app_language.dart';

/// Keep the first-launch choices and the General dropdown recognizable.
class AppLanguageIcon extends StatelessWidget {
  const AppLanguageIcon(this.language, {super.key, this.width = 22});

  final AppLanguage language;
  final double width;

  @override
  Widget build(BuildContext context) => switch (language) {
    AppLanguage.system => Icon(Icons.language_rounded, size: width),
    AppLanguage.en => LanguageFlag(FlagsCode.US, width: width),
    AppLanguage.id => LanguageFlag(FlagsCode.ID, width: width),
    AppLanguage.ja => LanguageFlag(FlagsCode.JP, width: width),
  };
}
