import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:provider/provider.dart';

import '../../../design/dialogs.dart';
import '../../../l10n/l10n.dart';
import '../../../models/chat_target.dart';
import '../../../models/enums/message_source.dart';
import '../../../services/settings_controller.dart';
import '../../../services/sources/source_manager.dart';
import '../../shared/source_identity.dart';

Future<void> connectChat(
  BuildContext context,
  MessageSource source, {
  bool video = false,
}) async {
  final target = await showDialog<ChatTarget>(
    context: context,
    builder: (_) => _ConnectDialog(source: source, video: video),
  );
  if (target != null && context.mounted) context.read<SourceManager>().start(target);
}

class _ConnectDialog extends HookWidget {
  const _ConnectDialog({required this.source, required this.video});
  final MessageSource source;
  final bool video;

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final mode = useState(video);
    final direct = mode.value;
    final saved = context.read<SettingsController>().get(Settings.forSource(source).channel);
    ChatTarget? parse(String value) =>
        direct ? ChatTarget.video(value) : ChatTarget.channel(source, value);
    late ChatTarget target;
    return EditDialog<ChatTarget>(
      title: Row(
        children: [
          SourceLogo(source, size: 34),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              direct ? strings.connectByVideo : strings.connectPlatform(source.label),
            ),
          ),
          if (source == MessageSource.youtube)
            PopupMenuButton<bool>(
              tooltip: strings.connectionOptions,
              onSelected: (value) => mode.value = value,
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: !direct,
                  child: Text(direct ? strings.useChannel : strings.useVideoId),
                ),
              ],
            ),
        ],
      ),
      fields: (submit) => TextFormField(
        key: ValueKey(direct),
        autofocus: true,
        initialValue: direct ? '' : saved,
        decoration: InputDecoration(
          labelText: direct ? strings.videoHint : source.channelHint(strings),
          helperText: direct ? strings.videoOneTime : null,
        ),
        validator: (input) => parse(input ?? '') != null
            ? null
            : direct
            ? strings.invalidVideo
            : source.invalidChannel(strings),
        onSaved: (input) => target = parse(input!)!,
        onFieldSubmitted: (_) => submit(),
      ),
      action: strings.connect,
      result: () => target,
    );
  }
}
