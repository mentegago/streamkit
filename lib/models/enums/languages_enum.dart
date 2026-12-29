enum Language {
  english('en-US', 'EN'),
  indonesian('id-ID', 'ID'),
  japanese('ja', 'JP'),
  french('fr', 'FR'),
  thai('th', 'TH', explicitOnly: true),
  arabic('ar', 'AR', explicitOnly: true),
  hindi('hi', 'HI', explicitOnly: true),
  russian('ru', 'RU', explicitOnly: true);

  const Language(this.google, this.forceCode, {this.explicitOnly = false});

  final String google;
  final String forceCode;

  /// Require '?' for codes such as HI and RU that occur in ordinary chat.
  final bool explicitOnly;

  static Language? fromGoogle(String code) =>
      values.where((language) => language.google == code).firstOrNull;

  static Language? fromForceCode(String code) => values
      .where(
        (language) =>
            code == '?${language.forceCode}' ||
            !language.explicitOnly && code == language.forceCode,
      )
      .firstOrNull;
}
