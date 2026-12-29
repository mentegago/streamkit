import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:provider/provider.dart';

import '../../design/controls.dart';
import '../../design/dialogs.dart';
import '../../design/panels.dart';
import '../../design/streamkit_theme.dart';
import '../../l10n/l10n.dart';
import '../../models/enums/message_source.dart';
import '../../services/sources/source_manager.dart';
import '../shared/settings_binding.dart';
import '../shared/source_identity.dart';
import 'editor_pane.dart';

class UserFilterSettings extends HookWidget {
  const UserFilterSettings({super.key});

  MessageSource _initialSource(BuildContext context) {
    final manager = context.read<SourceManager>();
    final settings = context.read<SettingsController>();
    final youtube = manager[MessageSource.youtube];
    final twitch = manager[MessageSource.twitch];
    if (manager.connectedCount == 1) {
      return youtube.status == SourceStatus.connected
          ? MessageSource.youtube
          : MessageSource.twitch;
    }
    if (youtube.running && !twitch.running) return MessageSource.youtube;
    return settings.get(Settings.youtube.configured) &&
            !settings.get(Settings.twitch.configured)
        ? MessageSource.youtube
        : MessageSource.twitch;
  }

  @override
  Widget build(BuildContext context) {
    // Choose once. Reconnects must never switch the list being edited.
    final selected = useState(useMemoized(() => _initialSource(context)));
    final source = selected.value;
    return Column(
      children: [
        ChoiceBar<MessageSource>(
          value: source,
          fill: source.fill,
          options: [
            for (final p in MessageSource.values)
              Choice(
                p,
                p.label,
                icon: SourceGlyph(
                  p,
                  size: 20,
                  color: p == source ? Colors.white : context.colors.onSurfaceVariant,
                ),
              ),
          ],
          onChanged: (next) => selected.value = next,
        ),
        const SizedBox(height: 20),
        Expanded(
          child: _UserList(key: ValueKey(source), source: source),
        ),
      ],
    );
  }
}

class _UserList extends StatelessWidget {
  const _UserList({super.key, required this.source});
  final MessageSource source;

  @override
  Widget build(BuildContext context) {
    final users = context.watchSetting(Settings.forSource(source).users).toList()..sort();
    final mode = Settings.forSource(source).whitelist;
    final allow = context.watchSetting(mode);
    final settings = context.read<SettingsController>();
    final legacy = context.watchSetting(Settings.legacyIds);
    final youtube = source == MessageSource.youtube;

    Future<void> edit([String? previous]) async {
      late String value;
      final result = await showDialog<String>(
        context: context,
        builder: (context) => EditDialog<String>(
          title: Text(youtube ? context.l10n.youtubeId : context.l10n.twitchUsername),
          action: context.l10n.save,
          result: () => value,
          fields: (submit) => TextFormField(
            initialValue: previous,
            autofocus: true,
            decoration: InputDecoration(
              labelText: youtube ? context.l10n.channelId : context.l10n.username,
              helperText: youtube ? context.l10n.channelIdHelp : null,
              helperMaxLines: 5,
            ),
            onFieldSubmitted: (_) => submit(),
            onSaved: (input) => value = input!,
            validator: (input) =>
                switch (settings.validateUser(source, input ?? '', previous)) {
                  UserInputError.invalid => context.l10n.invalidUser,
                  UserInputError.duplicate => context.l10n.duplicateUser,
                  null => null,
                },
          ),
        ),
      );
      if (result != null && context.mounted) {
        settings.editUser(source, previous: previous, value: result);
      }
    }

    return EditorPane(
      mode: FilterMode(setting: mode, users: true),
      title: context.l10n.platformUsers(source.label),
      action: allow ? context.l10n.allowUser : context.l10n.blockUser,
      onAdd: edit,
      count: users.length,
      empty: EmptyState(
        title: allow ? context.l10n.noAllowedUsers : context.l10n.noBlockedUsers,
        description: allow ? context.l10n.emptyUserAllow : context.l10n.emptyUserBlock,
        icon: Icons.people_outline,
      ),
      itemBuilder: (context, i) {
        final user = users[i];
        return EditorRow(
          key: ValueKey(user),
          index: i,
          editLabel: context.l10n.editUser,
          deleteLabel: context.l10n.deleteUser,
          leading: youtube && legacy.contains(user)
              ? Tooltip(message: context.l10n.legacyId, child: const Icon(Icons.info_outline))
              : const Icon(Icons.person_outline_rounded),
          content: Text(user),
          onEdit: () => edit(user),
          onRemove: () => settings.editUser(source, previous: user),
        );
      },
    );
  }
}
