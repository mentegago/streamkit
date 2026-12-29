import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

import '../../design/controls.dart';
import '../../design/settings_transition.dart';
import '../../design/streamkit_theme.dart';
import '../../l10n/l10n.dart';
import 'general_settings.dart';
import 'rule_settings.dart';
import 'speech_settings.dart';
import 'user_filter_settings.dart';

enum SettingsPage {
  speech(Icons.graphic_eq_rounded, SpeechSettings()),
  cleanup(Icons.auto_fix_high_outlined, CleanupSettings()),
  users(Icons.people_alt_outlined, UserFilterSettings(), editor: true),
  words(Icons.text_fields_rounded, WordFilterSettings(), editor: true),
  replacements(Icons.find_replace_rounded, ReplaceStringsSettings(), editor: true),
  beatSaber(Icons.sports_esports_outlined, BeatSaberSettings()),
  general(Icons.tune_rounded, GeneralSettings());

  const SettingsPage(this.icon, this.content, {this.editor = false});

  String label(AppLocalizations strings) => switch (this) {
    speech => strings.speech,
    cleanup => strings.cleanup,
    users => strings.users,
    words => strings.words,
    replacements => strings.replacements,
    beatSaber => strings.beatSaber,
    general => strings.general,
  };

  final IconData icon;
  final Widget content;
  final bool editor;

  Widget pane(EdgeInsets insets) {
    final key = PageStorageKey(this);
    // Editors own their lazy scroll view. Ordinary groups scroll as a whole.
    if (editor) {
      return Padding(key: key, padding: insets.copyWith(bottom: 0), child: content);
    }
    return SingleChildScrollView(key: key, padding: insets, child: content);
  }
}

class SettingsScreen extends HookWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final selected = useState(SettingsPage.speech);
    void back() => Navigator.of(context).maybePop();

    Widget layout(BuildContext context, BoxConstraints bounds) {
      final compact = bounds.maxWidth < 720 || context.usesLargeText;
      final entrance = compact ? SettingsEntrance.compactPane : SettingsEntrance.pane;
      const gutter = StreamKitTheme.windowInset;
      final insets = compact
          ? const EdgeInsets.all(18)
          : const EdgeInsets.fromLTRB(gutter, 32, gutter, gutter);
      return Flex(
        direction: compact ? Axis.vertical : Axis.horizontal,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SettingsNavigation(
            compact: compact,
            page: selected.value,
            onSelected: (page) => selected.value = page,
            onBack: back,
          ),
          Expanded(child: entrance.wrap(context, selected.value.pane(insets))),
        ],
      );
    }

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): back,
        const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true): back,
      },
      child: Focus(
        autofocus: true,
        child: Listener(
          onPointerDown: (event) {
            if (event.buttons == kBackMouseButton) back();
          },
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1024),
                child: LayoutBuilder(builder: layout),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SettingsNavigation extends StatelessWidget {
  const _SettingsNavigation({
    required this.compact,
    required this.page,
    required this.onSelected,
    required this.onBack,
  });

  final bool compact;
  final SettingsPage page;
  final ValueChanged<SettingsPage> onSelected;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final back = IconButton(
      tooltip: context.l10n.backToChat,
      onPressed: onBack,
      icon: const Icon(Icons.arrow_back_rounded),
    );
    return compact
        ? SettingsEntrance.compactNavigation.wrap(context, _dropdown(context, back))
        : _sidebar(context, back);
  }

  Widget _dropdown(BuildContext context, Widget back) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: Row(
      children: [
        back,
        const SizedBox(width: 12),
        Expanded(
          child: DropdownButtonHideUnderline(
            child: DropdownButton<SettingsPage>(
              isExpanded: true,
              value: page,
              items: [
                for (final option in SettingsPage.values)
                  DropdownMenuItem(value: option, child: Text(option.label(context.l10n))),
              ],
              onChanged: (next) {
                if (next != null) onSelected(next);
              },
            ),
          ),
        ),
      ],
    ),
  );

  Widget _sidebar(BuildContext context, Widget back) => Container(
    width: 240,
    margin: const EdgeInsets.only(
      left: StreamKitTheme.windowInset,
      top: 16,
      bottom: StreamKitTheme.windowInset,
    ),
    child: SettingsSurface.panel(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
            child: Row(
              children: [
                back,
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    context.l10n.settings,
                    style: context.type.titleLarge,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              key: const PageStorageKey('settings-sidebar'),
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              children: [
                for (final option in SettingsPage.values)
                  _NavigationItem(
                    page: option,
                    selected: option == page,
                    onTap: () => onSelected(option),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _NavigationItem extends StatelessWidget {
  const _NavigationItem({required this.page, required this.selected, required this.onTap});
  final SettingsPage page;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: SelectionButton(
        selected: selected,
        onPressed: onTap,
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
        child: Row(
          children: [
            Icon(page.icon, size: 19),
            const SizedBox(width: 12),
            Expanded(child: Text(page.label(context.l10n))),
          ],
        ),
      ),
    );
  }
}
