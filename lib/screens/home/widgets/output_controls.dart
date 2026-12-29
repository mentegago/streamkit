import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:provider/provider.dart';

import '../../../design/expanding_icon_button.dart';
import '../../../design/settings_transition.dart';
import '../../../design/streamkit_theme.dart';
import '../../../design/volume_fader.dart';
import '../../../l10n/l10n.dart';
import '../../../services/speech/speech_queue.dart';
import '../../shared/settings_binding.dart';

class OutputControls extends StatelessWidget {
  const OutputControls({super.key, required this.onSettings});
  final VoidCallback onSettings;

  // Each button owns its tooltip. Keeping their nodes separate prevents
  // Flutter from merging sibling overlay parents into the route's node.
  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    child: Container(
      constraints: const BoxConstraints(minHeight: StreamKitTheme.windowBarHeight),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        spacing: 10,
        children: [
          // Keep the pair centered as the queue appears, grows and clears.
          const Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              heightFactor: 1,
              child: _ClearQueue(),
            ),
          ),
          IntrinsicHeight(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                const _VolumeButton(),
                Tooltip(
                  message: context.l10n.settingsShortcut,
                  child: SettingsSurface.command(
                    child: OutlinedButton.icon(
                      onPressed: onSettings,
                      icon: const Icon(Icons.tune_rounded, size: 18),
                      label: Text(context.l10n.settings),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
        ],
      ),
    ),
  );
}

class _VolumeButton extends HookWidget {
  const _VolumeButton();

  @override
  Widget build(BuildContext context) {
    // Keep the usual footprint and allow space for “100%” and longer mute
    // labels when users enlarge desktop text.
    final width = MediaQuery.textScalerOf(context).scale(180).clamp(258.0, 360.0);
    const padding = 16.0;
    final volume = context.watchSetting(Settings.volume);
    final previous = useRef(100.0);
    if (volume > 0) previous.value = volume;
    final muted = volume == 0;
    final label = muted ? context.l10n.volumeMuted : context.l10n.volumeLevel(volume.round());
    void setVolume(double value) => context.setSetting(Settings.volume, value);

    return ExpandingIconButton(
      label: label,
      icon: Icon(
        muted
            ? Icons.volume_off_rounded
            : volume < 50
            ? Icons.volume_down_rounded
            : Icons.volume_up_rounded,
        color: muted ? context.colors.primary : context.colors.onSurface,
        size: 20,
      ),
      panelWidth: width + padding * 2,
      panel: Padding(
        padding: const EdgeInsets.symmetric(horizontal: padding, vertical: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              spacing: 8,
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: width / 2),
                  child: FittedBox(
                    alignment: Alignment.centerLeft,
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '${volume.round()}%',
                      style: context.type.titleLarge!.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => setVolume(muted ? previous.value : 0),
                      icon: Icon(
                        muted ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                        size: 18,
                      ),
                      label: Text(muted ? context.l10n.unmute : context.l10n.mute),
                    ),
                  ),
                ),
              ],
            ),
            VolumeFader(value: volume, onChanged: setVolume, autofocus: true),
          ],
        ),
      ),
    );
  }
}

class _ClearQueue extends StatelessWidget {
  const _ClearQueue();

  @override
  Widget build(BuildContext context) {
    final count = context.select<SpeechQueue, int>((queue) => queue.pendingCount);
    if (count == 0) return const SizedBox.shrink();
    final strings = context.l10n;
    return LayoutBuilder(
      builder: (context, box) {
        final compact = box.maxWidth < MediaQuery.textScalerOf(context).scale(160);
        return Tooltip(
          message: strings.clearQueue,
          excludeFromSemantics: true,
          child: TextButton.icon(
            onPressed: context.read<SpeechQueue>().clearPending,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            ),
            label: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                compact ? '$count' : strings.queuedMessages(count),
                semanticsLabel: strings.clearQueueAction(count),
                style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
              ),
            ),
            icon: compact
                ? const Icon(Icons.playlist_remove_rounded, size: 22)
                : const Icon(Icons.close_rounded, size: 16),
            iconAlignment: IconAlignment.end,
          ),
        );
      },
    );
  }
}
