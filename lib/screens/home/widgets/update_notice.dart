import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../design/dialogs.dart';
import '../../../design/panels.dart';
import '../../../design/streamkit_theme.dart';
import '../../../l10n/l10n.dart';
import '../../../services/sources/source_manager.dart';
import '../../../services/version_check_service.dart';

class UpdateNotice extends StatelessWidget {
  const UpdateNotice({super.key, required this.onRestart});

  final VoidCallback onRestart;

  @override
  Widget build(BuildContext context) {
    final notice = _notice(context, context.watch<VersionCheckService>());
    if (notice == null) return const SizedBox.shrink();
    return Padding(padding: const EdgeInsets.only(top: 12), child: notice);
  }

  Widget? _notice(BuildContext context, VersionCheckService service) {
    final strings = context.l10n;
    final release = service.release;
    if (release == null || service.dismissed) return null;
    final beta = release.beta;
    final manual = release.installer.url;
    final version = release.version;

    Future<void> download() async {
      if (!service.installed) {
        await launchUrl(manual, mode: LaunchMode.externalApplication);
        return;
      }
      if (beta) {
        final consent = await confirmAction(
          context,
          title: strings.switchVersion(version),
          description: strings.switchVersionHint,
          action: strings.switchToStable,
        );
        if (!consent || !context.mounted) return;
      }
      await service.download(switchToStable: beta);
    }

    Future<void> restart() async {
      if (beta || context.read<SourceManager>().running) {
        final consent = await confirmAction(
          context,
          title: beta ? strings.leaveBeta : strings.restartPrompt,
          description: strings.restartHint(version),
          action: strings.restartNow,
        );
        if (!consent || !context.mounted) return;
      }
      onRestart();
    }

    final actions = <Widget>[];
    void secondary(String text, VoidCallback action) =>
        actions.add(TextButton(onPressed: action, child: Text(text)));
    void primary(String text, VoidCallback action) =>
        actions.add(FilledButton(onPressed: action, child: Text(text)));
    void details() {
      final link = release.details;
      if (link != null) {
        secondary(strings.details, () => launchUrl(link, mode: LaunchMode.externalApplication));
      }
    }

    String title;
    String? subtitle;
    var icon = Icons.download_outlined;
    switch (service.phase) {
      case UpdatePhase.available:
        if (release.current) {
          if (release.announcement == null) return null;
          title = release.announcement!;
          icon = Icons.info_outline;
          details();
        } else if (beta) {
          icon = Icons.science_outlined;
          title = strings.usingBeta;
          subtitle = release.announcement ?? strings.betaHelp;
          secondary(strings.dismiss, service.dismiss);
          details();
          primary(service.installed ? strings.viewStable : strings.downloadStable, download);
        } else {
          title = strings.updateAvailable(version);
          subtitle = release.announcement ?? (service.installed ? strings.downloadHint : null);
          details();
          primary(strings.download, download);
        }
      case UpdatePhase.downloading:
        title = strings.downloadProgress(version, (service.progress * 100).round());
        secondary(strings.cancel, service.cancel);
      case UpdatePhase.verifying:
        title = strings.verifyDownload;
        icon = Icons.shield_outlined;
      case UpdatePhase.ready:
        icon = Icons.verified_user_outlined;
        title = strings.updateReady(version);
        subtitle = beta ? strings.stableOnClose : strings.updateOnClose;
        if (beta) secondary(strings.cancel, service.cancel);
        primary(strings.restartNow, restart);
      case UpdatePhase.failed:
        icon = Icons.error_outline;
        title = strings.downloadFailed;
        subtitle = strings.downloadAgainHint;
        if (beta) secondary(strings.cancel, service.cancel);
        secondary(
          strings.downloadManually,
          () => launchUrl(manual, mode: LaunchMode.externalApplication),
        );
        if (service.installed) primary(strings.downloadAgain, download);
      case UpdatePhase.installing:
        title = strings.preparingInstall;
      default:
        return null;
    }

    return _Notice(
      title: title,
      subtitle: subtitle,
      icon: icon,
      actions: actions,
      progress: service.phase == UpdatePhase.downloading ? service.progress : null,
      color: service.phase == UpdatePhase.failed
          ? context.colors.error
          : beta
          ? context.accents.caution
          : context.colors.primary,
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({
    required this.title,
    this.subtitle,
    required this.icon,
    required this.actions,
    required this.color,
    this.progress,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final Color color;
  final double? progress;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final message = Row(
      children: [
        Icon(icon, color: color),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: context.type.titleSmall,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
              if (subtitle != null)
                Text(
                  subtitle!,
                  style: context.caption,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              if (progress != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: LinearProgressIndicator(
                    value: progress,
                    borderRadius: StreamKitTheme.controlRadius,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
    return Panel(
      child: Container(
        constraints: const BoxConstraints(minHeight: 68),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        child: LayoutBuilder(
          builder: (context, box) {
            final narrow =
                box.maxWidth < 610 || MediaQuery.textScalerOf(context).scale(14) > 17;
            if (narrow && actions.isNotEmpty) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  message,
                  const SizedBox(height: 8),
                  Wrap(spacing: 6, children: actions),
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: message),
                if (actions.isNotEmpty) ...[
                  const SizedBox(width: 22),
                  Wrap(spacing: 6, children: actions),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
