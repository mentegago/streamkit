import '../../widgets/radio_settings.dart';
import '../../widgets/action_list_item.dart';
import '../../utils/theme_extensions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:provider/provider.dart';
import '../../models/config_model.dart';
import '../../models/enums/message_source.dart';
import '../../services/sources/source_manager.dart';
import '../../services/sources/source_service.dart';
import '../../widgets/inner_screen.dart';
import '../../widgets/config_container.dart';

class UserFilterSettingsScreen extends StatelessWidget {
  const UserFilterSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const InnerScreen(title: 'User Filter', children: [UserFilterContent()]);
}

class UserFilterContent extends HookWidget {
  const UserFilterContent({super.key});

  MessageSource _initialSource(SourceManager manager) {
    final youtube = manager[MessageSource.youtube];
    final twitch = manager[MessageSource.twitch];
    if (manager.connectedCount == 1) {
      return youtube.status == SourceStatus.connected
          ? MessageSource.youtube
          : MessageSource.twitch;
    }
    if (youtube.running && !twitch.running) return MessageSource.youtube;
    return manager.config.get(Settings.youtubeConfigured) &&
            !manager.config.get(Settings.twitchConfigured)
        ? MessageSource.youtube
        : MessageSource.twitch;
  }

  @override
  Widget build(BuildContext context) {
    // Choose once on entry so reconnects never switch the list being edited.
    final selected = useState(_initialSource(context.read<SourceManager>()));
    final transition = useAnimationController(
      initialValue: 1,
      duration: const Duration(milliseconds: 200),
    );
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final source = selected.value;
    final yt = source == MessageSource.youtube;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      SegmentedButton<MessageSource>(
        showSelectedIcon: false,
        style: SegmentedButton.styleFrom(
          selectedBackgroundColor:
              yt ? const Color(0xFFCC0000) : const Color(0xFF772CE8),
          selectedForegroundColor: Colors.white,
        ),
        expandedInsets: const EdgeInsets.symmetric(horizontal: 4),
        segments: [
          for (final p in platforms)
            ButtonSegment(value: p, label: Text(p.label)),
        ],
        selected: {source},
        onSelectionChanged: (v) {
          if (v.single == source) return;
          selected.value = v.single;
          transition.forward(from: reduceMotion ? 1 : 0);
        },
      ),
      const SizedBox(height: 24),
      AnimatedBuilder(
        animation: transition,
        builder: (context, child) {
          final progress = Curves.easeOutCubic.transform(transition.value);
          return Transform.translate(
            offset: Offset((yt ? 12 : -12) * (1 - progress), 0),
            child: Opacity(opacity: progress, child: child),
          );
        },
        child: _FilterPanel(key: ValueKey(source), source: source),
      ),
    ]);
  }
}

class _FilterPanel extends StatelessWidget {
  final MessageSource source;
  const _FilterPanel({super.key, required this.source});

  @override
  Widget build(BuildContext context) {
    final users = context.watchSetting(Settings.users(source)).toList()..sort();
    final mode = Settings.whitelist(source);
    final whitelist = context.watchSetting(mode);
    final config = context.read<Config>();
    final yt = source == MessageSource.youtube;
    final legacy = context.watchSetting(Settings.legacyIds);
    final theme = Theme.of(context);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      ConfigContainer(
        title: "How should the user filter work?",
        children: [
          RadioSettings<bool>(
            options: [
              RadioOption(
                value: false,
                title: "Block Mode",
                subtitle: "Skip messages from users in the list",
                icon: Icons.block,
                selectedColor: context.customColors.failure,
              ),
              RadioOption(
                value: true,
                title: "Allowlist Mode",
                subtitle: "Only read messages from users in the list",
                icon: Icons.check_circle_outline,
                selectedColor: context.customColors.success,
              ),
            ],
            selectedValue: whitelist,
            onChanged: (value) => mode.set(config, value),
          ),
        ],
      ),
      const SizedBox(height: 24),
      ConfigContainer(
          title: "User List",
          subtitle: Text(
            whitelist
                ? "Only messages from these users will be read"
                : "Messages from these users will not be read",
            style: theme.textTheme.bodySmall?.copyWith(
              color: whitelist
                  ? context.customColors.success
                  : context.customColors.failure,
              fontWeight: FontWeight.w800,
            ),
          ),
          right: FilledButton.icon(
            onPressed: () {
              _edit(context, source);
            },
            icon: const Icon(Icons.person_add, size: 18),
            label: Text(whitelist ? "Allow User" : "Block User"),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              backgroundColor: whitelist
                  ? context.customColors.success
                  : context.customColors.failure,
              foregroundColor: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          children: [
            for (final user in users) ...[
              if (user != users.first) const Divider(height: 1, indent: 48),
              ActionListItem(
                  title: user,
                  left: yt && legacy.contains(user)
                      ? const Tooltip(
                          message:
                              'Imported without case. Edit to restore exact matching.',
                          child: Icon(Icons.info_outline))
                      : const Icon(Icons.person),
                  actions: [
                    ActionButton(
                        icon: Icons.edit,
                        tooltip: 'Edit user',
                        onPressed: () => _edit(context, source, user)),
                    ActionButton(
                        icon: Icons.delete,
                        tooltip: 'Delete user',
                        color: Colors.red,
                        onPressed: () =>
                            config.editUser(source, previous: user)),
                  ]),
            ],
            if (users.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24.0),
                child: Center(
                  child: Column(
                    children: [
                      Icon(
                        Icons.people_outline,
                        size: 48,
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.3),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        whitelist
                            ? "No users allowed yet"
                            : "No users blocked yet",
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurface
                                  .withValues(alpha: 0.6),
                            ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        "Use the button above to add users",
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurface
                                  .withValues(alpha: 0.4),
                            ),
                      ),
                    ],
                  ),
                ),
              ),
          ]),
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
                      decoration: yt
                          ? const InputDecoration(
                              helperText:
                                  'Channel IDs are case-sensitive. On the channel page, open the description and choose Share channel → Copy channel ID.',
                              helperMaxLines: 5)
                          : null,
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
