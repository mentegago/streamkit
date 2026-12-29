import 'package:flutter/material.dart';

import '../../design/asset_icon.dart';
import '../../design/streamkit_theme.dart';
import '../../l10n/l10n.dart';
import '../../models/enums/message_source.dart';

extension SourceIdentity on MessageSource {
  String connectLabel(AppLocalizations l10n) => switch (this) {
    MessageSource.twitch => l10n.connectChannel,
    MessageSource.youtube => l10n.connectStream,
  };

  String channelHint(AppLocalizations l10n) => switch (this) {
    MessageSource.twitch => l10n.channelName,
    MessageSource.youtube => l10n.youtubeChannelHint,
  };

  String invalidChannel(AppLocalizations l10n) => switch (this) {
    MessageSource.twitch => l10n.invalidTwitchName,
    MessageSource.youtube => l10n.invalidYoutubeChannel,
  };

  Color accent(BuildContext context) => switch (this) {
    MessageSource.twitch => context.accents.twitch,
    MessageSource.youtube => context.accents.youtube,
  };

  Color get fill => switch (this) {
    MessageSource.twitch => StreamKitColors.twitchFill,
    MessageSource.youtube => StreamKitColors.youtubeFill,
  };
}

class SourceLogo extends StatelessWidget {
  const SourceLogo(this.source, {super.key, this.size = 44});
  final MessageSource source;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = source.accent(context);
    return Tooltip(
      message: source.label,
      child: Container(
        height: size,
        width: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(size * 0.25),
        ),
        child: SourceGlyph(source, size: size * 0.68, color: color),
      ),
    );
  }
}

class SourceGlyph extends StatelessWidget {
  const SourceGlyph(this.source, {super.key, this.size = 24, this.color = Colors.white});
  final MessageSource source;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      AssetIcon('assets/images/${source.name}_icon.svg', size: size, color: color);
}
