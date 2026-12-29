import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app_version.dart';
import '../../design/controls.dart';
import '../../l10n/l10n.dart';
import '../../services/version_check_service.dart';

class UpdateSettings extends StatelessWidget {
  const UpdateSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final service = context.watch<VersionCheckService>();
    if (service.key.isEmpty) return const SizedBox.shrink();
    final strings = context.l10n;
    final status = switch (service.phase) {
      UpdatePhase.offline => strings.checkFailed,
      UpdatePhase.checking => strings.checkingUpdates,
      UpdatePhase.unpublished => strings.noReleases,
      UpdatePhase.ready => strings.readyToInstall,
      UpdatePhase.downloading => strings.downloading,
      UpdatePhase.verifying => strings.verifyDownload,
      UpdatePhase.failed => strings.downloadAgainHint,
      UpdatePhase.available =>
        service.release!.current
            ? strings.upToDate
            : service.release!.beta
            ? strings.usingBeta
            : strings.updateAvailable(service.release!.version),
      UpdatePhase.installing => strings.preparingInstall,
      UpdatePhase.idle => strings.waitingToCheck,
    };

    Future<void> check() async {
      await service.check();
      if (context.mounted &&
          ModalRoute.of(context)?.isCurrent == true &&
          ![UpdatePhase.offline, UpdatePhase.checking].contains(service.phase) &&
          service.release?.current == false) {
        await Navigator.maybePop(context);
      }
    }

    return ControlGroup(
      title: strings.updates,
      children: [
        ControlRow(
          title: strings.checkForUpdates,
          subtitle: strings.versionStatus(appDisplayVersion, status),
          leading: const Icon(Icons.system_update_alt),
          onTap: service.busy ? null : check,
        ),
        if (service.release?.notes case final notes?) ...[
          ControlRow(
            title: strings.releaseNotes,
            leading: const Icon(Icons.article_outlined),
            trailing: const Icon(Icons.open_in_new),
            onTap: () => launchUrl(notes, mode: LaunchMode.externalApplication),
          ),
        ],
      ],
    );
  }
}
