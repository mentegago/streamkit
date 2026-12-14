import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:provider/provider.dart';
import '../../models/chat_history.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../models/enums/message_source.dart';
import '../../models/messages/chat_message.dart';
import '../../services/sources/source_manager.dart';
import 'chat_text.dart';

class ChatView extends HookWidget {
  const ChatView({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final filter = useState<MessageSource?>(null);
    final scroll = useScrollController();
    return Scaffold(
      body: Column(children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [
              Color.alphaBlend(
                  colors.primary.withValues(alpha: .12), colors.surface),
              colors.surfaceContainerLow,
            ], begin: Alignment.topLeft, end: Alignment.bottomRight),
            border: Border(
                bottom: BorderSide(
                    color: colors.outlineVariant.withValues(alpha: .5))),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 12, 12),
            child: Column(children: [
              Row(children: [
                Icon(Icons.forum_rounded, color: colors.primary, size: 21),
                const SizedBox(width: 9),
                const Expanded(
                    child: Text('Session chat',
                        style: TextStyle(
                            fontSize: 19,
                            letterSpacing: -.4,
                            fontWeight: FontWeight.w700))),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                for (final source in [null, ...platforms])
                  Expanded(
                      child: Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: filter.value == source
                            ? colors.onPrimaryContainer
                            : colors.onSurfaceVariant,
                        backgroundColor: filter.value == source
                            ? colors.primaryContainer
                            : Colors.transparent,
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        minimumSize: const Size(0, 34),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () {
                        if (scroll.hasClients) scroll.jumpTo(0);
                        filter.value = source;
                      },
                      child: Semantics(
                          selected: filter.value == source,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child:
                                Row(mainAxisSize: MainAxisSize.min, children: [
                              if (source != null) ...[
                                _Logo(source, size: 18),
                                const SizedBox(width: 5),
                              ],
                              Text(source?.label ?? 'All chat',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600)),
                            ]),
                          )),
                    ),
                  )),
              ]),
            ]),
          ),
        ),
        Expanded(child: _ChatFeed(filter: filter.value, scroll: scroll)),
      ]),
    );
  }
}

class _ChatFeed extends HookWidget {
  const _ChatFeed({required this.filter, required this.scroll});
  final MessageSource? filter;
  final ScrollController scroll;

  @override
  Widget build(BuildContext context) {
    final history = context.watch<ChatHistory>();
    final colors = Theme.of(context).colorScheme;
    final away = useListenableSelector(
        scroll, () => scroll.hasClients && scroll.offset > 0);
    final paused = useMemoized(
      () => away ? history.snapshot(filter) : null,
      [history, filter, away],
    );
    final total = history.count(filter);
    final frozen = paused?.length ?? 0;
    final count = frozen > 0 ? frozen : total;
    final unread = total - count;
    if (count == 0) {
      return Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.forum_outlined, size: 36, color: colors.primary),
        const SizedBox(height: 12),
        Text('Waiting for ${filter?.label ?? "Twitch or YouTube"} chat…',
            style: TextStyle(color: colors.onSurfaceVariant)),
      ]));
    }
    return Stack(children: [
      SelectionArea(
          child: ListView.builder(
        reverse: true,
        controller: scroll,
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: count,
        itemBuilder: (context, index) {
          final message = frozen > 0
              ? paused!.newestAt(index)
              : history.newestAt(filter, index);
          return _ChatRow(key: ObjectKey(message), message: message);
        },
      )),
      if (away)
        Positioned(
            bottom: 14,
            left: 0,
            right: 0,
            child: Center(
                child: FilledButton.icon(
              onPressed: () => scroll.animateTo(0,
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOut),
              icon: const Icon(Icons.arrow_downward_rounded, size: 17),
              label: Text(switch (unread) {
                0 => 'Jump to latest',
                1 => '1 new message',
                _ => '$unread new messages',
              }),
            ))),
    ]);
  }
}

class _Logo extends StatelessWidget {
  const _Logo(this.source, {required this.size, this.white = false});
  final MessageSource source;
  final double size;
  final bool white;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final color = source == MessageSource.twitch
        ? (dark ? const Color(0xffc39bff) : const Color(0xff7627ec))
        : (dark ? const Color(0xffff727c) : const Color(0xffd91c31));
    return SvgPicture.asset('assets/images/${source.name}_icon.svg',
        width: size,
        height: size,
        colorFilter:
            ColorFilter.mode(white ? Colors.white : color, BlendMode.srcIn));
  }
}

class _ChatRow extends StatelessWidget {
  const _ChatRow({super.key, required this.message});
  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final hue =
        [260, 174, 335, 211, 32, 145, 300][message.username.hashCode % 7];
    final accent =
        HSLColor.fromAHSL(1, hue.toDouble(), dark ? .76 : .66, dark ? .78 : .35)
            .toColor();
    final name = message.username.replaceFirst(RegExp('^@'), '');
    final avatar = message.avatarUrl;
    final time = TimeOfDay.fromDateTime(message.sentAt.toLocal());
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Tooltip(
          message: message.source.label,
          child: SizedBox.square(
            dimension: 38,
            child: Stack(clipBehavior: Clip.none, children: [
              CircleAvatar(
                radius: 19,
                foregroundImage: avatar == null ? null : NetworkImage(avatar),
                onForegroundImageError: avatar == null ? null : (_, __) {},
                backgroundColor: Color.alphaBlend(
                    accent.withValues(alpha: .18), colors.surface),
                child: Text(name.characters.firstOrNull?.toUpperCase() ?? '?',
                    style:
                        TextStyle(color: accent, fontWeight: FontWeight.bold)),
              ),
              Positioned(
                  right: -3,
                  bottom: -2,
                  child: Container(
                    padding: const EdgeInsets.all(1),
                    decoration: BoxDecoration(
                      color: message.source == MessageSource.twitch
                          ? const Color(0xff8134e8)
                          : const Color(0xffe51f35),
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(color: colors.surface, width: 2),
                    ),
                    child: _Logo(message.source, size: 14, white: true),
                  )),
            ]),
          ),
        ),
        const SizedBox(width: 13),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
                child: Text(message.username,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: accent,
                        fontWeight: FontWeight.w700,
                        fontSize: 14))),
            const SizedBox(width: 8),
            Text(time.format(context),
                style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 11,
                    fontFeatures: const [FontFeature.tabularFigures()])),
          ]),
          const SizedBox(height: 2),
          ChatText(message),
        ])),
      ]),
    );
  }
}
