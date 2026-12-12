import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:provider/provider.dart';
import '../../models/config_model.dart';
import '../../models/enums/message_source.dart';
import '../../services/sources/source_manager.dart';
import '../../widgets/inner_screen.dart';
import '../../widgets/config_container.dart';

class UserFilterSettingsScreen extends HookWidget {
  const UserFilterSettingsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final selected = useState(MessageSource.twitch);
    final source = selected.value;
    final users = context.watchSetting(Settings.users(source)).toList()..sort();
    final mode = Settings.whitelist(source);
    final whitelist = context.watchSetting(mode);
    final config = context.read<Config>();
    final yt = source == MessageSource.youtube;
    final legacy = context.watchSetting(Settings.legacyIds);
    return InnerScreen(title: 'User Filter', children: [
      SegmentedButton<MessageSource>(segments: [
        for (final p in platforms) ButtonSegment(value: p, label: Text(p.label))
      ], selected: {
        source
      }, onSelectionChanged: (v) => selected.value = v.single),
      ConfigContainer(title: source.label, children: [
        SwitchListTile(
            title: const Text('Whitelist mode'),
            subtitle: Text(whitelist
                ? 'Read only users on this list.'
                : 'Skip users on this list.'),
            value: whitelist,
            onChanged: (v) => mode.set(config, v)),
        if (yt)
          const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                  'Use a channel ID, including capitalization. On the channel page, open the description, then Share channel → Copy channel ID.')),
        for (final user in users)
          ListTile(
              title: Text(user),
              subtitle: yt && legacy.contains(user)
                  ? const Text(
                      'Imported without case. Edit to restore exact matching.')
                  : null,
              onTap: () => _edit(context, source, user),
              trailing: IconButton(
                  tooltip: 'Remove',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => config.editUser(source, previous: user))),
        ListTile(
            leading: const Icon(Icons.add),
            title: Text(yt ? 'Add channel ID' : 'Add username'),
            onTap: () => _edit(context, source))
      ])
    ]);
  }

  Future<void> _edit(BuildContext context, MessageSource source,
      [String? previous]) async {
    final yt = source == MessageSource.youtube;
    final config = context.read<Config>();
    final form = GlobalKey<FormState>();
    String? value;
    final result = await showDialog<String>(
        context: context,
        builder: (ctx) {
          void submit() {
            if (form.currentState!.validate()) {
              form.currentState!.save();
              Navigator.pop(ctx, value);
            }
          }

          return AlertDialog(
              title: Text(yt ? 'YouTube channel ID' : 'Twitch username'),
              content: Form(
                  key: form,
                  child: TextFormField(
                      initialValue: previous,
                      autofocus: true,
                      onFieldSubmitted: (_) => submit(),
                      onSaved: (v) => value = v,
                      validator: (v) =>
                          config.validateUser(source, v ?? "", previous))),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Cancel')),
                FilledButton(onPressed: submit, child: const Text('Save'))
              ]);
        });
    if (result != null) {
      config.editUser(source, previous: previous, value: result);
    }
  }
}
