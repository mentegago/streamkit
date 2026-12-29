import 'package:flutter/material.dart';

import 'streamkit_theme.dart';

const sectionGap = SizedBox(height: 24);

/// One surface treatment for boxes and lazily built lists.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child});

  Panel.list({super.key, required List<Widget> children})
    : child = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (index, item) in children.indexed) ...[
            if (index > 0) const Divider(indent: 20, endIndent: 20),
            item,
          ],
        ],
      );

  final Widget child;

  static RoundedRectangleBorder _shape(BuildContext context) => RoundedRectangleBorder(
    borderRadius: StreamKitTheme.panelRadius,
    side: BorderSide(color: context.colors.outlineVariant),
  );

  static ShapeDecoration decoration(BuildContext context) =>
      ShapeDecoration(color: context.colors.surfaceContainer, shape: _shape(context));

  @override
  Widget build(BuildContext context) => Material(
    color: context.colors.surfaceContainer,
    shape: _shape(context),
    clipBehavior: Clip.antiAlias,
    child: child,
  );
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.description, this.action});

  final String title;
  final String? description;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(title, style: context.type.titleLarge),
              ),
            ),
            if (action != null) ...[const SizedBox(width: 12), action!],
          ],
        ),
        if (description != null) ...[
          const SizedBox(height: 4),
          Text(description!, style: context.caption),
        ],
      ],
    ),
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
  });
  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 28),
          const SizedBox(height: 12),
          Text(title, style: context.type.titleMedium, textAlign: TextAlign.center),
          const SizedBox(height: 4),
          Text(description, style: context.caption, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}

class Tag extends StatelessWidget {
  const Tag(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: context.colors.onSurfaceVariant.withValues(alpha: 0.10),
      borderRadius: const BorderRadius.all(Radius.circular(5)),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Text(
        label,
        style: context.type.labelMedium!.copyWith(
          color: context.colors.onSurfaceVariant,
          letterSpacing: 0,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}
