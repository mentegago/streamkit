import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

import 'panels.dart';
import 'slider_cap.dart';
import 'streamkit_theme.dart';

/// Common geometry for links, commands, switches and editable list items.
class ControlLayout extends StatelessWidget {
  const ControlLayout({super.key, this.leading, required this.body, this.trailing});

  final Widget? leading;
  final Widget body;
  final Widget? trailing;

  static const _inset = 16.0;
  static const _gap = 12.0;
  static double _leadingWidth(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(26).clamp(26, 60);
  static double textInset(BuildContext context) => _inset + _leadingWidth(context) + _gap;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 48),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: _inset, vertical: 8),
      child: Row(
        children: [
          if (leading != null) ...[
            SizedBox(
              width: _leadingWidth(context),
              child: Center(child: leading),
            ),
            const SizedBox(width: _gap),
          ],
          Expanded(child: body),
          if (trailing != null) ...[const SizedBox(width: _gap), trailing!],
        ],
      ),
    ),
  );
}

class ControlDivider extends StatelessWidget {
  const ControlDivider({super.key});

  @override
  Widget build(BuildContext context) => Divider(indent: ControlLayout.textInset(context));
}

class ControlRow extends StatelessWidget {
  const ControlRow({
    super.key,
    required this.title,
    required this.onTap,
    this.leading,
    this.trailing,
    this.subtitle,
    this.destructive = false,
    this.titleColor,
    this.semanticTitle,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool destructive;
  final Color? titleColor;
  final String? semanticTitle;

  @override
  Widget build(BuildContext context) {
    final color = titleColor ?? (destructive ? context.colors.error : context.colors.onSurface);
    return InkWell(
      onTap: onTap,
      child: ControlLayout(
        leading: leading == null
            ? null
            : IconTheme.merge(
                data: IconThemeData(
                  color: destructive ? color : context.colors.onSurfaceVariant,
                ),
                child: leading!,
              ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              semanticsLabel: semanticTitle,
              style: context.type.bodyMedium!.copyWith(color: color),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 2),
              Text(subtitle!, style: context.caption),
            ],
          ],
        ),
        trailing: trailing,
      ),
    );
  }
}

class ToggleRow extends StatelessWidget {
  const ToggleRow({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.leading,
    this.subtitle,
    this.accent,
    this.semanticTitle,
  });

  final String? semanticTitle;
  final Color? accent;
  final String title;
  final String? subtitle;
  final Widget? leading;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      toggled: value,
      child: ControlRow(
        title: title,
        subtitle: subtitle,
        leading: leading,
        onTap: () => onChanged(!value),
        titleColor: accent,
        semanticTitle: semanticTitle,
        trailing: _SwitchTrack(value: value, onChanged: onChanged, accent: accent),
      ),
    ),
  );
}

/// The row is the single tap, focus and accessibility target. The cap also
/// accepts horizontal drags, including when the row sits in a scrolling list.
class _SwitchTrack extends HookWidget {
  const _SwitchTrack({required this.value, required this.onChanged, this.accent});

  final Color? accent;
  final bool value;
  final ValueChanged<bool> onChanged;
  static const _width = 50.0;
  static const _inset = 3.0;
  static const _thumb = SliderCap.switchThumb();

  @override
  Widget build(BuildContext context) {
    final drag = useState<double?>(null);
    final travel = _width - 2 * _inset - _thumb.size.width;
    final position = (drag.value ?? (value ? 1.0 : 0.0)).clamp(0.0, 1.0);
    final colors = context.accents;
    final track = accent ?? Color.lerp(colors.inactiveTrack, colors.activeTrack, position)!;
    return GestureDetector(
      excludeFromSemantics: true,
      dragStartBehavior: DragStartBehavior.down,
      onHorizontalDragStart: (_) => drag.value = value ? 1 : 0,
      onHorizontalDragUpdate: (details) => drag.value = drag.value! + details.delta.dx / travel,
      onHorizontalDragCancel: () => drag.value = null,
      onHorizontalDragEnd: (_) {
        final next = drag.value! >= 0.5;
        drag.value = null;
        if (next != value) onChanged(next);
      },
      child: AnimatedContainer(
        duration: drag.value != null || MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : Durations.short3,
        curve: Curves.easeOutCubic,
        alignment: Alignment(position * 2 - 1, 0),
        width: _width,
        height: _thumb.size.height + 2 * _inset,
        padding: const EdgeInsets.all(_inset - 1),
        decoration: BoxDecoration(
          borderRadius: StreamKitTheme.controlRadius,
          color: track,
          border: Border.all(color: const Color(0x26000000)),
        ),
        child: _thumb,
      ),
    );
  }
}

class ControlGroup extends StatelessWidget {
  const ControlGroup({
    super.key,
    required this.title,
    required this.children,
    this.description,
    this.action,
  });

  final String title;
  final String? description;
  final List<Widget> children;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      SectionHeader(title, description: description, action: action),
      Panel(child: ControlRows(children: children)),
    ],
  );
}

class ControlRows extends StatelessWidget {
  const ControlRows({super.key, required this.children, this.animateSize = false});

  final List<Widget> children;
  final bool animateSize;

  static const duration = Durations.medium1;

  @override
  Widget build(BuildContext context) {
    final rows = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (index, child) in children.indexed) ...[
          if (index != 0) const ControlDivider(),
          child,
        ],
      ],
    );
    if (!animateSize || MediaQuery.disableAnimationsOf(context)) return rows;
    return AnimatedSize(
      duration: duration,
      alignment: Alignment.topCenter,
      curve: Curves.easeInOutCubic,
      child: rows,
    );
  }
}

/// Selection must update foreground and background in the same frame.
/// ButtonStyleButton otherwise defers clearing the fill as elevation drops.
class SelectionButton extends StatelessWidget {
  const SelectionButton({
    super.key,
    required this.selected,
    required this.onPressed,
    required this.child,
    this.padding = const EdgeInsets.all(10),
    this.fill = StreamKitColors.butter,
    this.foreground = StreamKitColors.ink,
  });

  final bool selected;
  final VoidCallback onPressed;
  final Widget child;
  final EdgeInsets padding;
  final Color fill;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Semantics(
        selected: selected,
        inMutuallyExclusiveGroup: true,
        child: TextButton(
          onPressed: onPressed,
          style: ButtonStyle(
            animationDuration: Duration.zero,
            backgroundBuilder: selected ? StreamKitTheme.selectionFace : null,
            elevation: WidgetStatePropertyAll(selected ? 1 : 0),
            shadowColor: const WidgetStatePropertyAll(Colors.black),
            backgroundColor: WidgetStatePropertyAll(selected ? fill : Colors.transparent),
            foregroundColor: WidgetStatePropertyAll(
              selected ? foreground : context.colors.onSurfaceVariant,
            ),
            padding: WidgetStatePropertyAll(padding),
          ),
          child: child,
        ),
      ),
    );
  }
}

class Choice<T> {
  const Choice(this.value, this.label, {this.icon});
  final T value;
  final String label;
  final Widget? icon;
}

class ChoiceBar<T extends Object> extends StatelessWidget {
  const ChoiceBar({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.fill,
  });

  final List<Choice<T>> options;
  final T value;
  final ValueChanged<T> onChanged;
  final Color? fill;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: context.colors.surfaceContainerLow,
      border: Border.all(color: context.colors.outlineVariant),
      borderRadius: StreamKitTheme.panelRadius,
    ),
    child: Row(
      spacing: 4,
      children: [
        for (final option in options)
          Expanded(
            child: SelectionButton(
              selected: option.value == value,
              onPressed: () => onChanged(option.value),
              fill: fill ?? context.colors.surfaceContainerHigh,
              foreground: fill == null ? context.colors.onSurface : Colors.white,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (option.icon != null) ...[option.icon!, const SizedBox(width: 8)],
                  Flexible(child: Text(option.label, textAlign: TextAlign.center)),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}
