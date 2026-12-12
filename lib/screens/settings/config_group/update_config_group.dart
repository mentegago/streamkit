import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../app_version.dart';
import '../../../services/version_check_service.dart';
import '../../../widgets/config_container.dart';

class UpdateConfigGroup extends StatelessWidget {
  const UpdateConfigGroup({super.key});

  @override
  Widget build(BuildContext context) {
    final service = context.watch<VersionCheckService>();
    if (service.key.isEmpty) return const SizedBox.shrink();
    return ConfigContainer(title: 'Updates', children: [
      ListTile(
          title: const Text('StreamKit $appDisplayVersion'),
          subtitle: Text(switch (service.phase) {
            UpdatePhase.offline =>
              'Couldn’t check for updates. Try again later.',
            UpdatePhase.checking => 'Checking for updates…',
            UpdatePhase.unpublished => 'No releases available yet.',
            UpdatePhase.ready => 'Ready to install',
            UpdatePhase.downloading => 'Downloading…',
            UpdatePhase.verifying => 'Checking the download…',
            UpdatePhase.failed => 'Download the update again to install it.',
            UpdatePhase.available => service.release!.current
                ? 'You’re up to date.'
                : service.release!.beta
                    ? 'You’re using the StreamKit beta.'
                    : 'StreamKit ${service.release!.version} is available.',
            UpdatePhase.installing => 'Preparing to install…',
            UpdatePhase.idle => 'Waiting to check for updates.',
          }),
          trailing: TextButton(
              onPressed: service.busy
                  ? null
                  : () async {
                      await service.check();
                      if (context.mounted &&
                          ![UpdatePhase.offline, UpdatePhase.checking]
                              .contains(service.phase) &&
                          service.release?.current == false) {
                        Navigator.pop(context);
                      }
                    },
              child: const Text('Check for updates'))),
      if (service.release?.notes case final notes?)
        ListTile(
            title: const Text('Release notes'),
            trailing: const Icon(Icons.open_in_new),
            onTap: () =>
                launchUrl(notes, mode: LaunchMode.externalApplication)),
    ]);
  }
}
