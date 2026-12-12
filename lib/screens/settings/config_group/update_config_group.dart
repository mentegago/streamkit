import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../app_version.dart';
import '../../../services/version_check_service.dart';
import '../../../widgets/config_container.dart';
import '../../../widgets/menu_settings.dart';

class UpdateConfigGroup extends StatelessWidget {
  const UpdateConfigGroup({super.key});

  @override
  Widget build(BuildContext context) {
    final service = context.watch<VersionCheckService>();
    if (service.key.isEmpty) return const SizedBox.shrink();
    final status = switch (service.phase) {
      UpdatePhase.offline => 'Couldn’t check for updates. Try again later.',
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
    };

    Future<void> check() async {
      await service.check();
      if (context.mounted &&
          ![UpdatePhase.offline, UpdatePhase.checking]
              .contains(service.phase) &&
          service.release?.current == false) {
        Navigator.pop(context);
      }
    }

    return ConfigContainer(title: 'Updates', children: [
      MenuSettings(
        title: 'Check for updates',
        subtitle: 'StreamKit $appDisplayVersion · $status',
        left: const Icon(Icons.system_update_alt),
        onPressed: service.busy ? null : check,
      ),
      if (service.release?.notes case final notes?) ...[
        const Divider(height: 1, indent: 50),
        MenuSettings(
          title: 'Release notes',
          left: const Icon(Icons.article_outlined),
          right: const Icon(Icons.open_in_new),
          onPressed: () =>
              launchUrl(notes, mode: LaunchMode.externalApplication),
        ),
      ],
    ]);
  }
}
