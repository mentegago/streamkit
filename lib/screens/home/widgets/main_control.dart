import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';
import '../../../models/config_model.dart';
import '../../../models/enums/message_source.dart';
import '../../../services/sources/source_manager.dart';
import '../../../services/sources/source_service.dart';
import '../../../utils/youtube_util.dart';

class MainControl extends StatelessWidget {
  const MainControl({super.key});
  @override
  Widget build(BuildContext context) {
    final manager = context.watch<SourceManager>();
    final active = platforms
        .where((p) => context.watchSetting(Settings.configured(p)))
        .toList();
    final first = active.isEmpty;
    final theme = Theme.of(context);
    return SingleChildScrollView(
        child: Center(
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 540),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(first ? 'Connect your chat' : 'Chat Reader',
                      style: theme.textTheme.headlineMedium
                          ?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Text(
                      first
                          ? 'Choose a platform to start. You can connect both at any time.'
                          : '${manager.connectedCount} of ${active.length} connected',
                      style: theme.textTheme.bodyMedium),
                  const SizedBox(height: 20),
                  if (first)
                    Row(children: [
                      for (final p in platforms)
                        Expanded(
                            child: Card(
                                clipBehavior: Clip.antiAlias,
                                child: InkWell(
                                    onTap: () => _edit(context, p),
                                    child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 30),
                                        child: Column(children: [
                                          _logo(p, 40),
                                          const SizedBox(height: 14),
                                          Text(p.label,
                                              style:
                                                  theme.textTheme.titleLarge),
                                          const SizedBox(height: 4),
                                          Text(p == MessageSource.twitch
                                              ? 'Connect a channel'
                                              : 'Connect a stream'),
                                        ])))))
                    ])
                  else ...[
                    for (final p in active) _SourceCard(p, key: ValueKey(p)),
                    const SizedBox(height: 10),
                    for (final p in platforms.where((p) => !active.contains(p)))
                      TextButton.icon(
                          icon: const Icon(Icons.add),
                          label: Text('Connect ${p.label}'),
                          onPressed: () => _edit(context, p)),
                    if (active.where((p) => manager[p].running).length > 1)
                      OutlinedButton.icon(
                          onPressed: manager.stopAll,
                          icon: const Icon(Icons.stop),
                          label: const Text('Stop all')),
                  ]
                ]))));
  }
}

Widget _logo(MessageSource p, double size) =>
    SvgPicture.asset('assets/images/${p.name}_icon.svg',
        width: size, height: size);

String? _target(MessageSource p, String input) {
  final raw = input.trim();
  if (p == MessageSource.youtube) return raw.youtubeVideoId;
  return RegExp(r'^[a-zA-Z0-9_]{1,25}$').hasMatch(raw)
      ? raw.toLowerCase()
      : null;
}

Future<void> _edit(BuildContext context, MessageSource p) async {
  final manager = context.read<SourceManager>();
  final config = context.read<Config>();
  final yt = p == MessageSource.youtube;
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
            title: Text('Connect ${p.label}'),
            content: SizedBox(
                width: 380,
                child: Form(
                    key: form,
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TextFormField(
                              autofocus: true,
                              initialValue: yt
                                  ? manager[p].target
                                  : config.get(Settings.channel),
                              decoration: InputDecoration(
                                  labelText: yt
                                      ? 'Live stream URL or video ID'
                                      : 'Channel name'),
                              validator: (v) => _target(p, v ?? '') == null
                                  ? (yt
                                      ? 'Enter a YouTube link or 11-character ID.'
                                      : 'Enter a valid Twitch username.')
                                  : null,
                              onSaved: (v) => value = _target(p, v!),
                              onFieldSubmitted: (_) => submit()),
                          const SizedBox(height: 16),
                          Text(yt
                              ? 'Start manually for each stream.'
                              : config.get(Settings.resumeOnLaunch)
                                  ? 'If you close StreamKit while running, Twitch will reconnect next time.'
                                  : 'Automatic resume is off in Settings.')
                        ]))),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel')),
              FilledButton(onPressed: submit, child: const Text('Connect'))
            ]);
      });
  if (result != null && context.mounted) manager.start(p, result);
}

class _SourceCard extends HookWidget {
  final MessageSource platform;
  const _SourceCard(this.platform, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = platform;
    final yt = p == MessageSource.youtube;
    final manager = context.watch<SourceManager>();
    final state = manager[p];
    final status = state.status;
    final ready = status == SourceStatus.idle || status == SourceStatus.ended;
    final channel = context.watchSetting(Settings.channel);
    final last = context.watchSetting(Settings.lastVideo);
    final controller = useTextEditingController();
    final error = useState<String?>(null);
    final theme = Theme.of(context);
    final (label, color) = switch (status) {
      SourceStatus.connected => (
          'Connected',
          theme.brightness == Brightness.dark
              ? Colors.greenAccent
              : Colors.green.shade800
        ),
      SourceStatus.connecting => ('Connecting…', theme.colorScheme.primary),
      SourceStatus.reconnecting => ('Reconnecting', theme.colorScheme.primary),
      SourceStatus.failed => ('Failed', theme.colorScheme.error),
      SourceStatus.ended => ('Ended', theme.colorScheme.onSurfaceVariant),
      SourceStatus.idle => ('Ready', theme.colorScheme.onSurfaceVariant),
    };
    void start() {
      final target =
          _target(p, ready ? (yt ? controller.text : channel) : state.target);
      if (target == null) {
        if (yt) {
          error.value = 'Enter a YouTube URL or video ID.';
        } else {
          _edit(context, p);
        }
        return;
      }
      error.value = null;
      controller.clear();
      manager.start(p, target);
    }

    return Card(
        child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 12, 16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                _logo(p, 22),
                const SizedBox(width: 10),
                Text(p.label, style: theme.textTheme.titleMedium),
                const Spacer(),
                Icon(Icons.circle, size: 9, color: color),
                const SizedBox(width: 6),
                Text(label, style: TextStyle(color: color)),
                PopupMenuButton<String>(
                    onSelected: (item) {
                      if (item == 'edit') {
                        _edit(context, p);
                      } else {
                        manager.stop(p, remove: true);
                      }
                    },
                    itemBuilder: (_) => [
                          PopupMenuItem(
                              value: 'edit',
                              child:
                                  Text(yt ? 'Change stream' : 'Edit channel')),
                          const PopupMenuItem(
                              value: 'remove', child: Text('Remove source'))
                        ])
              ]),
              Row(children: [
                Expanded(
                    child: yt && ready
                        ? TextField(
                            controller: controller,
                            onSubmitted: (_) => start(),
                            decoration: InputDecoration(
                                isDense: true,
                                hintText: 'Paste video URL or ID',
                                errorText: error.value,
                                suffixIcon: last.isEmpty
                                    ? null
                                    : IconButton(
                                        tooltip: 'Use last video',
                                        icon: const Icon(Icons.history),
                                        onPressed: () {
                                          controller.text = last;
                                          error.value = null;
                                        })))
                        : SelectableText(yt ? state.target : channel,
                            style: theme.textTheme.bodyLarge)),
                const SizedBox(width: 16),
                if (state.running)
                  OutlinedButton(
                      onPressed: () => manager.stop(p),
                      child: Text(
                          status == SourceStatus.connected ? 'Stop' : 'Cancel'))
                else
                  FilledButton(
                      onPressed: start, child: Text(ready ? 'Start' : 'Retry'))
              ]),
              if (state.detail.isNotEmpty)
                Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(state.detail, style: TextStyle(color: color))),
            ])));
  }
}
