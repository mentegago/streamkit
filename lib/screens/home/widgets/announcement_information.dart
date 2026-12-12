import 'package:bitsdojo_window/bitsdojo_window.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../models/config_model.dart';
import '../../../services/sources/source_manager.dart';
import '../../../services/version_check_service.dart';

class AnnouncementInformation extends StatelessWidget {
  const AnnouncementInformation({super.key});

  @override
  Widget build(BuildContext context) {
    final service = context.watch<VersionCheckService>();
    final release = service.release;
    final notify = context.watchSetting(Settings.notifyUpdates);
    final install = context.watchSetting(Settings.installOnExit);
    if (release == null ||
        service.dismissed ||
        (!notify && !service.manual && service.phase != UpdatePhase.failed)) {
      return const SizedBox.shrink();
    }

    final beta = release.beta;
    final manual = release.installer.url;
    final version = release.version;
    final colors = Theme.of(context).colorScheme;
    final failed = service.phase == UpdatePhase.failed;
    final background = failed
        ? colors.errorContainer
        : beta
            ? (Theme.of(context).brightness == Brightness.dark
                ? const Color(0xff48331a)
                : const Color(0xffffedcd))
            : colors.primaryContainer;
    final foreground = failed
        ? colors.onErrorContainer
        : beta
            ? colors.onSurface
            : colors.onPrimaryContainer;

    Future<void> confirm(
        String title, String body, String action, VoidCallback accept) async {
      final yes = await showDialog<bool>(
          context: context,
          builder: (ctx) =>
              AlertDialog(title: Text(title), content: Text(body), actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Cancel')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text(action)),
              ]));
      if (yes == true && context.mounted) accept();
    }

    void download() {
      if (!service.installed) {
        launchUrl(manual, mode: LaunchMode.externalApplication);
      } else if (beta) {
        confirm(
            'Switch to StreamKit $version?',
            'Once the download finishes, StreamKit will install the stable version when you close it. You may lose some beta features.',
            'Switch to stable',
            () => service.download(switchToStable: true));
      } else {
        service.download();
      }
    }

    void restart() {
      Future<void> close() async {
        await service.onExit(restart: true);
        appWindow.close();
      }

      final sources = context.read<SourceManager>();
      if (beta || platforms.any((platform) => sources[platform].running)) {
        confirm(
            beta ? 'Leave the beta?' : 'Restart StreamKit now?',
            'Chat Reader will pause while StreamKit restarts with version $version.',
            'Restart now',
            close);
      } else {
        close();
      }
    }

    final actions = <Widget>[];
    void secondary(String text, VoidCallback action) => actions.add(TextButton(
        onPressed: action,
        style: TextButton.styleFrom(foregroundColor: foreground),
        child: Text(text)));
    void primary(String text, VoidCallback action) =>
        actions.add(FilledButton(onPressed: action, child: Text(text)));
    void details() {
      final link = release.details;
      if (link != null) {
        secondary('Details',
            () => launchUrl(link, mode: LaunchMode.externalApplication));
      }
    }

    String title;
    String? subtitle;
    var icon = Icons.download_outlined;
    switch (service.phase) {
      case UpdatePhase.available:
        if (release.current) {
          if (release.announcement == null) return const SizedBox.shrink();
          title = release.announcement!;
          icon = Icons.info_outline;
          details();
        } else if (beta) {
          icon = Icons.science_outlined;
          title = 'You’re using the StreamKit beta';
          subtitle = release.announcement ??
              'If you run into problems, you can switch to the stable version.';
          secondary('Dismiss', service.dismiss);
          details();
          primary(service.installed ? 'View stable version' : 'Download stable',
              download);
        } else {
          title = 'StreamKit $version is available';
          subtitle = release.announcement ??
              (service.installed
                  ? 'Chat Reader will keep running during the download.'
                  : null);
          details();
          primary('Download', download);
        }
      case UpdatePhase.downloading:
        title =
            'Downloading StreamKit $version · ${(service.progress * 100).round()}%';
        secondary('Cancel', service.cancel);
      case UpdatePhase.verifying:
        title = 'Checking the download…';
        icon = Icons.shield_outlined;
      case UpdatePhase.ready:
        icon = Icons.verified_user_outlined;
        title = 'StreamKit $version is ready';
        subtitle = beta
            ? 'The stable version will install when you close StreamKit.'
            : install
                ? 'The update will install when you close StreamKit.'
                : 'Restart StreamKit to install the update.';
        if (beta) secondary('Cancel', service.cancel);
        primary('Restart now', restart);
      case UpdatePhase.failed:
        icon = Icons.error_outline;
        title = 'Something went wrong with the download';
        subtitle = 'Download the update again to install it.';
        if (beta) secondary('Cancel', service.cancel);
        secondary('Download manually',
            () => launchUrl(manual, mode: LaunchMode.externalApplication));
        if (service.installed) primary('Download again', download);
      case UpdatePhase.installing:
        title = 'Preparing to install…';
      default:
        return const SizedBox.shrink();
    }

    return Material(
        color: background,
        elevation: 2,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            child: Row(children: [
              Icon(icon, color: foreground),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontWeight: FontWeight.w600, color: foreground)),
                    if (subtitle != null)
                      Text(subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: foreground)),
                    if (service.phase == UpdatePhase.downloading)
                      Padding(
                        padding: const EdgeInsets.only(top: 8, right: 8),
                        child: LinearProgressIndicator(
                          value: service.progress,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                  ])),
              const SizedBox(width: 12),
              ...actions,
            ])));
  }
}
