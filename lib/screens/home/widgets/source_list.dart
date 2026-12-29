import 'package:flutter/material.dart';

import '../../../design/panels.dart';
import '../../../design/setup_choices.dart';
import '../../../l10n/l10n.dart';
import '../../../models/enums/message_source.dart';
import '../../shared/settings_binding.dart';
import '../../shared/source_identity.dart';
import 'connect_dialog.dart';
import 'source_row.dart';

/// One vertical list at every width. Stable keys keep the other channel's
/// draft and focus intact when a source is added or removed.
class SourceList extends StatelessWidget {
  const SourceList({super.key});

  @override
  Widget build(BuildContext context) {
    final configured = [
      for (final source in MessageSource.values)
        if (context.watchSetting(Settings.forSource(source).configured)) source,
    ];
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: context.l10n.chatSources,
      child: configured.isEmpty
          ? SetupChoices(
              title: context.l10n.connectYourChat,
              options: [
                for (final source in MessageSource.values)
                  SetupOption(
                    leading: SourceLogo(source),
                    title: source.label,
                    hint: source.connectLabel(context.l10n),
                    accent: source.accent(context),
                    onPressed: () => connectChat(context, source),
                  ),
              ],
            )
          : ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Panel.list(
                    children: [
                      for (final source in configured) SourceRow(source, key: ValueKey(source)),
                    ],
                  ),
                  for (final source in MessageSource.values)
                    if (!configured.contains(source))
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: TextButton.icon(
                          onPressed: () => connectChat(context, source),
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: Text(context.l10n.connectPlatform(source.label)),
                        ),
                      ),
                ],
              ),
            ),
    );
  }
}
