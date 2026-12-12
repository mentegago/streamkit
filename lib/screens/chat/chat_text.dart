import 'package:flutter/material.dart';
import '../../models/enums/message_source.dart';
import '../../models/messages/chat_message.dart';

class ChatText extends StatelessWidget {
  const ChatText(this.message, {super.key});
  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final catalog = message.betterTtv;
    if (catalog == null) return _content(context, const {});
    return ValueListenableBuilder(
      valueListenable: catalog,
      builder: (context, images, _) => _content(context, images),
    );
  }

  Widget _content(BuildContext context, Map<String, String> images) {
    // Twitch can include the IRC line terminator in the message payload.
    final raw = message.source == MessageSource.twitch
        ? message.rawMessage.replaceFirst(RegExp(r'[\r\n]+$'), '')
        : message.rawMessage;
    final spans = <InlineSpan>[];
    final size = MediaQuery.textScalerOf(context).scale(26);
    void emote(String code, String? url, [String? unicode]) {
      if (url == null && unicode == null) {
        spans.add(TextSpan(text: code));
        return;
      }
      final fallback = Text(unicode ?? code,
          style: unicode == null ? null : const TextStyle(fontSize: 22));
      spans.add(WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: Tooltip(
          message: code,
          child: url == null
              ? fallback
              : Image.network(
                  url,
                  width: size,
                  height: size,
                  fit: BoxFit.contain,
                  semanticLabel: code,
                  errorBuilder: (_, __, ___) => fallback,
                ),
        ),
      ));
    }

    final positions = [...message.emotePositions];
    if (images.isNotEmpty) {
      for (final match in RegExp(r'\S+').allMatches(raw)) {
        final url = images[match[0]];
        if (url != null &&
            !message.emotePositions.any((e) =>
                e.startPosition < match.end && e.endPosition >= match.start)) {
          positions.add(EmotePosition(
              startPosition: match.start,
              endPosition: match.end - 1,
              imageUrl: url));
        }
      }
      positions.sort((a, b) => a.startPosition.compareTo(b.startPosition));
    }
    var cursor = 0;
    for (final position in positions) {
      final start = position.startPosition;
      final end = position.endPosition + 1;
      if (start < cursor || end <= start || end > raw.length) continue;
      if (start > cursor) {
        spans.add(TextSpan(text: raw.substring(cursor, start)));
      }
      emote(raw.substring(start, end), position.imageUrl, position.unicode);
      cursor = end;
    }
    const style = TextStyle(fontSize: 15, height: 1.43);
    if (cursor == 0) return Text(raw, style: style);
    if (cursor < raw.length) spans.add(TextSpan(text: raw.substring(cursor)));
    return Text.rich(TextSpan(children: spans), style: style);
  }
}
