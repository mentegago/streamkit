import 'package:flutter/material.dart';

import '../../design/controls.dart';
import '../../design/panels.dart';
import '../../design/streamkit_theme.dart';
import '../../l10n/l10n.dart';
import '../shared/settings_binding.dart';

class FilterMode extends StatelessWidget {
  const FilterMode({super.key, required this.setting, required this.users});

  final SettingKey<bool> setting;
  final bool users;

  @override
  Widget build(BuildContext context) {
    final allow = context.watchSetting(setting);
    final strings = context.l10n;
    final description = switch ((users, allow)) {
      (true, true) => strings.allowUsers,
      (true, false) => strings.blockUsers,
      (false, true) => strings.allowWords,
      (false, false) => strings.blockWords,
    };
    final color = allow ? context.accents.connected : context.colors.error;
    return Panel(
      child: ToggleRow(
        leading: Icon(
          allow ? Icons.check_circle_outline_rounded : Icons.block_rounded,
          color: color,
        ),
        title: allow ? strings.allowMode : strings.blockMode,
        // A screen reader announces on/off. Name the option that is on.
        semanticTitle: strings.allowMode,
        subtitle: description,
        accent: color,
        value: allow,
        onChanged: (next) => context.setSetting(setting, next),
      ),
    );
  }
}

/// Long lists and the header share one scroll position, including during drag.
class EditorPane extends StatelessWidget {
  const EditorPane({
    super.key,
    required this.title,
    required this.action,
    required this.onAdd,
    required this.empty,
    required this.count,
    required this.itemBuilder,
    this.mode,
    this.description,
    this.onReorder,
  });

  final String title;
  final String action;
  final String? description;
  final VoidCallback onAdd;
  final Widget? mode;
  final EmptyState empty;
  final int count;
  final IndexedWidgetBuilder itemBuilder;
  final ReorderCallback? onReorder;

  @override
  Widget build(BuildContext context) {
    final reorder = onReorder;
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (mode != null) ...[mode!, sectionGap],
              SectionHeader(
                title,
                description: description,
                action: FilledButton.icon(
                  icon: const Icon(Icons.add, size: 18),
                  onPressed: onAdd,
                  label: Text(action),
                ),
              ),
            ],
          ),
        ),
        if (count == 0)
          SliverToBoxAdapter(child: Panel(child: empty))
        else
          DecoratedSliver(
            decoration: Panel.decoration(context),
            sliver: reorder == null
                ? SliverList.builder(itemCount: count, itemBuilder: itemBuilder)
                : SliverReorderableList(
                    itemCount: count,
                    itemBuilder: itemBuilder,
                    onReorder: reorder,
                  ),
          ),
        const SliverToBoxAdapter(child: sectionGap),
      ],
    );
  }
}

class EditorRow extends StatelessWidget {
  const EditorRow({
    super.key,
    required this.index,
    required this.editLabel,
    required this.deleteLabel,
    required this.leading,
    required this.content,
    required this.onEdit,
    required this.onRemove,
    this.reorderable = false,
  });

  final int index;
  final String editLabel;
  final String deleteLabel;
  final Widget leading;
  final Widget content;
  final VoidCallback onEdit;
  final VoidCallback onRemove;
  final bool reorderable;

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: Column(
      children: [
        if (index > 0) const ControlDivider(),
        ControlLayout(
          leading: leading,
          body: content,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: editLabel,
                icon: const Icon(Icons.edit_outlined),
                onPressed: onEdit,
              ),
              IconButton(
                tooltip: deleteLabel,
                icon: Icon(Icons.delete_outline_rounded, color: context.colors.error),
                onPressed: onRemove,
              ),
              if (reorderable)
                Tooltip(
                  message: context.l10n.dragToReorder,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    child: ReorderableDragStartListener(
                      index: index,
                      child: const Padding(
                        padding: EdgeInsets.all(8),
                        child: Icon(Icons.drag_indicator_rounded),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}
