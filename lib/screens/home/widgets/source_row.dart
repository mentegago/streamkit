import 'dart:math' show max;

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:provider/provider.dart';

import '../../../design/streamkit_theme.dart';
import '../../../l10n/l10n.dart';
import '../../../models/chat_target.dart';
import '../../../models/enums/message_source.dart';
import '../../../services/sources/source_manager.dart';
import '../../../services/speech/speech_queue.dart';
import '../../shared/settings_binding.dart';
import '../../shared/source_identity.dart';
import 'connect_dialog.dart';

class SourceRow extends HookWidget {
  const SourceRow(this.source, {super.key});
  final MessageSource source;

  @override
  Widget build(BuildContext context) {
    final state = context.select<SourceManager, Connection>((manager) => manager[source]);
    final manager = context.read<SourceManager>();
    final saved = context.watchSetting(Settings.forSource(source).channel);
    final editable = state.status.editable;
    final input = useTextEditingController(text: saved, keys: [saved, editable]);
    final invalid = useState(false);
    final strings = context.l10n;
    final scaler = MediaQuery.textScalerOf(context);

    void start() {
      final target = ChatTarget.channel(source, input.text);
      if (target == null) {
        invalid.value = true;
        return;
      }
      invalid.value = false;
      manager.start(target);
    }

    final status = state.status == SourceStatus.idle
        ? null
        : _SourceStatus(source, state.status);

    // The channel field and two lines of metadata have different intrinsic
    // heights. Keep the controls still as the source starts or stops.
    Widget channel({required bool compact}) => ConstrainedBox(
      constraints: BoxConstraints(minHeight: max(50, scaler.scale(50))),
      child: Row(
        children: [
          SourceLogo(source),
          const SizedBox(width: 14),
          Expanded(
            child: editable
                ? TextField(
                    controller: input,
                    onChanged: (_) => invalid.value = false,
                    onSubmitted: (_) => start(),
                    decoration: InputDecoration(
                      hintText: source.channelHint(strings),
                      errorText: invalid.value ? source.invalidChannel(strings) : null,
                    ),
                  )
                : _ChannelInfo(state, status: compact ? null : status),
          ),
        ],
      ),
    );
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _SourceButton(source: source, status: state.status, onStart: start),
        const SizedBox(width: 4),
        _SourceMenu(source: source, editable: editable),
      ],
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 12, 16),
      child: LayoutBuilder(
        builder: (context, box) {
          final compact = box.maxWidth < scaler.scale(496);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (compact) ...[
                channel(compact: true),
                const SizedBox(height: 10),
                Wrap(
                  alignment: status == null ? WrapAlignment.end : WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [if (status != null) status, actions],
                ),
              ] else
                Row(
                  spacing: 16,
                  children: [
                    Expanded(child: channel(compact: false)),
                    if (editable && status != null) status,
                    actions,
                  ],
                ),
              if (state.detail case final detail?)
                Padding(
                  padding: const EdgeInsets.only(left: 58, top: 6),
                  child: Text(
                    detail.message(strings, source.label),
                    style: context.caption.copyWith(
                      color: state.status == SourceStatus.failed ? context.colors.error : null,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _SourceButton extends StatelessWidget {
  const _SourceButton({required this.source, required this.status, required this.onStart});

  final MessageSource source;
  final SourceStatus status;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final manager = context.read<SourceManager>();
    final strings = context.l10n;
    final start = (Icons.play_arrow_rounded, strings.start);
    final stop = (Icons.stop_rounded, strings.stop);
    final cancel = (Icons.close_rounded, strings.cancel);
    final retry = (Icons.refresh_rounded, strings.retry);
    final actions = [start, stop, cancel, retry];
    final current = switch (status) {
      SourceStatus.idle || SourceStatus.ended => start,
      SourceStatus.connected => stop,
      SourceStatus.failed => retry,
      SourceStatus.waiting || SourceStatus.connecting || SourceStatus.reconnecting => cancel,
    };
    // Size the key to its widest translation, so a state change doesn't
    // move the user's target or the text alongside it.
    final face = IndexedStack(
      index: actions.indexOf(current),
      alignment: Alignment.center,
      children: [
        for (final (icon, label) in actions)
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 7,
            children: [Icon(icon, size: 18), Text(label)],
          ),
      ],
    );
    const padding = EdgeInsets.symmetric(horizontal: 14, vertical: 8);
    if (status.running) {
      return OutlinedButton(
        style: OutlinedButton.styleFrom(padding: padding),
        onPressed: () => manager.stop(source),
        child: face,
      );
    }
    return FilledButton(
      style: FilledButton.styleFrom(
        padding: padding,
        backgroundColor: status.editable ? source.fill : null,
        foregroundColor: status.editable ? Colors.white : null,
      ),
      onPressed: status.editable ? onStart : () => manager.retry(source),
      child: face,
    );
  }
}

class _ChannelInfo extends StatelessWidget {
  const _ChannelInfo(this.state, {required this.status});
  final Widget? status;
  final Connection state;

  @override
  Widget build(BuildContext context) {
    final info = state.metadata;
    final name = info?.channel ?? state.target;
    final detail = switch (info) {
      _ when state.status == SourceStatus.waiting && info != null => state.target,
      (isLive: false, channel: _, title: _) => context.l10n.streamOffline,
      (isLive: true, channel: _, title: final title) => title ?? context.l10n.streamLive,
      null => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Tooltip(
          message: name,
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.type.titleMedium,
          ),
        ),
        if (status != null || detail != null) ...[
          const SizedBox(height: 3),
          if (detail == null) status! else _summary(context, detail),
        ],
      ],
    );
  }

  Widget _summary(BuildContext context, String detail) {
    final title = Tooltip(
      message: detail,
      child: Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.caption),
    );
    if (status == null) return title;
    return LayoutBuilder(
      builder: (context, box) => Row(
        children: [
          // Let long translated states wrap while leaving room for the title.
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: box.maxWidth * 0.75),
            child: status,
          ),
          Container(
            height: 12,
            width: 1,
            color: context.colors.outline,
            margin: const EdgeInsets.symmetric(horizontal: 10),
          ),
          Expanded(child: title),
        ],
      ),
    );
  }
}

class _SourceStatus extends StatelessWidget {
  const _SourceStatus(this.source, this.status);
  final MessageSource source;
  final SourceStatus status;

  @override
  Widget build(BuildContext context) {
    final speaking = context.select<SpeechQueue, bool>(
      (queue) => queue.speakingSource == source,
    );
    final strings = context.l10n;
    final (label, color) = switch (status) {
      SourceStatus.connected => (strings.connected, context.accents.connected),
      SourceStatus.waiting => (strings.waitingForStream, context.colors.primary),
      SourceStatus.connecting => (strings.connecting, context.colors.primary),
      SourceStatus.reconnecting => (strings.reconnecting, context.accents.caution),
      SourceStatus.failed => (strings.failed, context.colors.error),
      SourceStatus.ended => (strings.ended, context.colors.onSurfaceVariant),
      SourceStatus.idle => throw StateError('Idle sources have no status indicator'),
    };
    final connected = status == SourceStatus.connected;
    final style = context.caption.copyWith(color: color, fontWeight: FontWeight.w600);
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        SizedBox.square(
          dimension: 16,
          child: connected && speaking
              ? Icon(Icons.graphic_eq_rounded, size: 16, color: color)
              : Center(
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: color,
                      boxShadow: [
                        BoxShadow(color: color.withValues(alpha: 0.13), spreadRadius: 3),
                      ],
                    ),
                  ),
                ),
        ),
        // Both labels share a single slot. Speech must not shift or truncate
        // the adjacent stream title each time a message starts or finishes.
        Flexible(
          child: connected
              ? IndexedStack(
                  index: speaking ? 1 : 0,
                  alignment: Alignment.centerLeft,
                  children: [
                    Text(label, style: style),
                    Text(strings.speaking, style: style),
                  ],
                )
              : Text(label, style: style),
        ),
      ],
    );
  }
}

extension on ConnectionDetail {
  String message(AppLocalizations strings, String platform) {
    final reason = switch (problem) {
      SourceProblem.disconnected => strings.disconnected,
      SourceProblem.unreachable => strings.unreachable(platform),
      SourceProblem.timedOut => strings.timedOut,
      SourceProblem.couldNotConnect => strings.couldNotConnect,
      SourceProblem.rateLimited => strings.rateLimited,
      SourceProblem.videoUnavailable => strings.videoUnavailable,
      SourceProblem.unavailable => strings.unavailable(platform),
      SourceProblem.noLiveStream => strings.noLiveStream,
      SourceProblem.chatNotEnabled => strings.chatNotEnabled,
      SourceProblem.unexpectedResponse => strings.unexpectedResponse(platform),
      SourceProblem.streamEnded => strings.streamEnded,
      SourceProblem.chatUnavailable => strings.chatUnavailable,
      SourceProblem.unexpectedChatResponse => strings.unexpectedChatResponse,
    };
    return retrySeconds == null ? reason : strings.retryAfter(reason, retrySeconds!);
  }
}

enum _SourceAction { edit, video, remove }

class _SourceMenu extends StatelessWidget {
  const _SourceMenu({required this.source, required this.editable});
  final MessageSource source;
  final bool editable;

  @override
  Widget build(BuildContext context) {
    final youtube = source == MessageSource.youtube;
    return PopupMenuButton<_SourceAction>(
      tooltip: context.l10n.platformOptions(source.label),
      icon: const Icon(Icons.more_vert_rounded),
      onSelected: (action) {
        switch (action) {
          case _SourceAction.edit:
          case _SourceAction.video:
            connectChat(context, source, video: action == _SourceAction.video);
          case _SourceAction.remove:
            context.read<SourceManager>().stop(source, remove: true);
        }
      },
      itemBuilder: (_) => [
        if (!editable)
          PopupMenuItem(
            value: _SourceAction.edit,
            child: Text(youtube ? context.l10n.changeChannel : context.l10n.editChannel),
          ),
        if (youtube)
          PopupMenuItem(value: _SourceAction.video, child: Text(context.l10n.useVideoId)),
        PopupMenuItem(
          value: _SourceAction.remove,
          child: Text(context.l10n.removeSource, style: TextStyle(color: context.colors.error)),
        ),
      ],
    );
  }
}
