import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../design/centered_content.dart';
import '../../l10n/l10n.dart';
import '../../services/settings_controller.dart';
import 'widgets/output_controls.dart';
import 'widgets/source_list.dart';
import 'widgets/update_notice.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.onRestart, required this.onSettings});
  final VoidCallback onSettings;
  final VoidCallback onRestart;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final notice = context.read<SettingsController>().notice;
      if (notice != null) {
        final strings = context.l10n;
        final message = switch (notice.issue) {
          SettingsIssue.newerVersion => strings.settingsTooNew,
          SettingsIssue.recovered => strings.settingsRecovered(notice.keys.join(', ')),
          SettingsIssue.backup => strings.settingsBackup,
          SettingsIssue.invalid => strings.settingsInvalid,
          SettingsIssue.unreadable => strings.settingsUnreadable,
        };
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      }
    });
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.comma, control: true): widget.onSettings,
    },
    child: Focus(
      autofocus: true,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: CenteredContent(
            content: const SourceList(),
            footer: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 860),
              child: UpdateNotice(onRestart: widget.onRestart),
            ),
          ),
        ),
        bottomNavigationBar: OutputControls(onSettings: widget.onSettings),
      ),
    ),
  );
}
