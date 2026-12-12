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
                  Text(first ? 'Connect your chat' : 'StreamKit Chat Reader',
                      style: theme.textTheme.headlineMedium
                          ?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 24),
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
                                          _logo(context, p, 40),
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
                    Card(
                      elevation: 0,
                      margin: EdgeInsets.zero,
                      color: theme.colorScheme.surfaceContainer,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: BorderSide(
                            color: theme.colorScheme.outlineVariant
                                .withValues(alpha: 0.45)),
                      ),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        for (final p in active) ...[
                          if (p != active.first)
                            const Divider(height: 1, indent: 20, endIndent: 20),
                          _SourceCard(p, key: ValueKey(p)),
                        ]
                      ]),
                    ),
                    for (final p
                        in platforms.where((p) => !active.contains(p))) ...[
                      const SizedBox(height: 10),
                      TextButton.icon(
                          icon: const Icon(Icons.add),
                          label: Text('Connect ${p.label}'),
                          onPressed: () => _edit(context, p)),
                    ]
                  ]
                ]))));
  }
}

Widget _logo(BuildContext context, MessageSource p, double size,
        {Color? color}) =>
    SvgPicture.asset(
      'assets/images/${p.name}_icon.svg',
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(
        color ?? Theme.of(context).colorScheme.onSurface,
        BlendMode.srcIn,
      ),
    );

String? _target(MessageSource p, String input, {bool video = false}) {
  final raw = input.trim();
  if (p == MessageSource.youtube) {
    return video ? raw.youtubeVideoId : raw.youtubeChannel;
  }
  return RegExp(r'^[a-zA-Z0-9_]{1,25}$').hasMatch(raw)
      ? raw.toLowerCase()
      : null;
}

Future<void> _edit(BuildContext context, MessageSource p,
    {bool video = false}) async {
  final manager = context.read<SourceManager>();
  final config = context.read<Config>();
  final yt = p == MessageSource.youtube;
  final form = GlobalKey<FormState>();
  String? value;
  final result = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setState) {
            void submit() {
              if (form.currentState!.validate()) {
                form.currentState!.save();
                Navigator.pop(ctx, value);
              }
            }

            return AlertDialog(
                title: Row(children: [
                  Expanded(
                      child: Text(video
                          ? 'Connect by video ID'
                          : 'Connect ${p.label}')),
                  if (yt)
                    PopupMenuButton<bool>(
                      onSelected: (value) => setState(() => video = value),
                      itemBuilder: (_) => [
                        PopupMenuItem(
                            value: !video,
                            child: Text(video ? 'Use channel' : 'Use video ID'))
                      ],
                    ),
                ]),
                content: SizedBox(
                    width: 380,
                    child: Form(
                        key: form,
                        child: TextFormField(
                            key: ValueKey(video),
                            autofocus: true,
                            initialValue: video
                                ? ''
                                : config.get(yt
                                    ? Settings.youtubeChannel
                                    : Settings.channel),
                            decoration: InputDecoration(
                                labelText: yt
                                    ? (video
                                        ? 'Video URL or ID'
                                        : '@handle or channel URL')
                                    : 'Channel name'),
                            validator: (v) => _target(p, v ?? '',
                                        video: video) ==
                                    null
                                ? (yt
                                    ? (video
                                        ? 'Enter a YouTube link or 11-character ID.'
                                        : 'Enter a YouTube @handle or channel URL.')
                                    : 'Enter a valid Twitch username.')
                                : null,
                            onSaved: (v) =>
                                value = _target(p, v!, video: video),
                            onFieldSubmitted: (_) => submit()))),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel')),
                  FilledButton(onPressed: submit, child: const Text('Connect'))
                ]);
          }));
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
    final waiting = status == SourceStatus.waiting;
    final ready = status == SourceStatus.idle || status == SourceStatus.ended;
    final last =
        context.watchSetting(yt ? Settings.youtubeChannel : Settings.channel);
    final controller =
        useTextEditingController(text: last, keys: [last, ready]);
    final error = useState<String?>(null);
    final theme = Theme.of(context);
    final (label, color) = switch (status) {
      SourceStatus.connected => (
          'Connected',
          theme.brightness == Brightness.dark
              ? Colors.greenAccent
              : Colors.green.shade800
        ),
      SourceStatus.waiting => ('Waiting for stream', theme.colorScheme.primary),
      SourceStatus.connecting => ('Connecting…', theme.colorScheme.primary),
      SourceStatus.reconnecting => ('Reconnecting', theme.colorScheme.primary),
      SourceStatus.failed => ('Failed', theme.colorScheme.error),
      SourceStatus.ended => ('Ended', theme.colorScheme.onSurfaceVariant),
      SourceStatus.idle => ('Ready', theme.colorScheme.onSurfaceVariant),
    };
    void start() {
      if (!ready) {
        manager.start(p, state.target);
        return;
      }
      final target = _target(p, controller.text);
      if (target == null) {
        error.value = yt
            ? 'Enter a YouTube @handle or channel URL.'
            : 'Enter a valid Twitch username.';
        return;
      }
      error.value = null;
      manager.start(p, target);
    }

    final dark = theme.brightness == Brightness.dark;
    final brand = yt ? const Color(0xFFC01F30) : const Color(0xFF7228D9);
    final accent =
        dark ? (yt ? const Color(0xFFFF8087) : const Color(0xFFC19AFF)) : brand;
    final colors = theme.colorScheme;
    final metadata = status == SourceStatus.connected ? state.metadata : null;
    final title = metadata?.title;
    final subtitleStyle =
        theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 8, 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: dark ? 0.14 : 0.09),
              borderRadius: BorderRadius.circular(14),
            ),
            alignment: Alignment.center,
            child: Tooltip(
                message: p.label, child: _logo(context, p, 30, color: accent)),
          ),
          const SizedBox(width: 14),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(
                    waiting
                        ? state.metadata?.channel ?? state.target
                        : metadata?.channel ?? p.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 3),
                if (ready)
                  TextField(
                      controller: controller,
                      onChanged: (_) => error.value = null,
                      onSubmitted: (_) => start(),
                      decoration: InputDecoration(
                          isDense: true,
                          contentPadding:
                              const EdgeInsets.symmetric(vertical: 6),
                          hintStyle: theme.textTheme.bodyMedium
                              ?.copyWith(color: colors.onSurfaceVariant),
                          hintText:
                              yt ? '@handle or channel URL' : 'Channel name',
                          errorText: error.value))
                else if (waiting)
                  Text(label, style: subtitleStyle)
                else if (metadata?.isLive == false)
                  Text('Stream offline', style: subtitleStyle)
                else if (title != null)
                  Tooltip(
                      message: title,
                      child: Text(title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: subtitleStyle))
                else if (metadata != null)
                  Text('Stream live', style: subtitleStyle)
                else
                  SelectableText(state.target, style: subtitleStyle),
              ])),
          const SizedBox(width: 12),
          if (!ready && !waiting) ...[
            DecoratedBox(
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.circle, size: 7, color: color),
                    const SizedBox(width: 6),
                    Text(label,
                        style: theme.textTheme.labelMedium
                            ?.copyWith(color: color)),
                  ]),
                )),
            const SizedBox(width: 16),
          ],
          if (state.running)
            FilledButton.tonal(
              style: FilledButton.styleFrom(
                  backgroundColor: colors.surfaceContainerHighest,
                  foregroundColor: colors.onSurface),
              onPressed: () => manager.stop(p),
              child: Text(status == SourceStatus.connected ? 'Stop' : 'Cancel'),
            )
          else
            FilledButton(
                style: ready
                    ? FilledButton.styleFrom(
                        backgroundColor: brand, foregroundColor: Colors.white)
                    : null,
                onPressed: start,
                child: Text(ready ? 'Start' : 'Retry')),
          PopupMenuButton<String>(
              onSelected: (item) {
                if (item == 'edit' || item == 'video') {
                  _edit(context, p, video: item == 'video');
                } else {
                  manager.stop(p, remove: true);
                }
              },
              itemBuilder: (_) => [
                    if (!ready)
                      PopupMenuItem(
                          value: 'edit',
                          child: Text(yt ? 'Change channel' : 'Edit channel')),
                    if (yt)
                      const PopupMenuItem(
                          value: 'video', child: Text('Use video ID')),
                    const PopupMenuItem(
                        value: 'remove', child: Text('Remove source'))
                  ]),
        ]),
        if (state.detail.isNotEmpty)
          Padding(
              padding: const EdgeInsets.only(left: 60, top: 8, right: 16),
              child: Text(state.detail,
                  style: theme.textTheme.bodySmall?.copyWith(color: color))),
      ]),
    );
  }
}
