import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

import 'streamkit_theme.dart';

/// An icon key that opens a small panel above the command bar. The key stays
/// in the tab order and keeps its hit target while its face lifts away.
class ExpandingIconButton extends HookWidget {
  const ExpandingIconButton({
    super.key,
    required this.label,
    required this.icon,
    required this.panelWidth,
    required this.panel,
  });

  final String label;
  final Icon icon;
  final double panelWidth;
  final Widget panel;

  @override
  Widget build(BuildContext context) {
    final focus = useFocusNode();
    final panelFocus = useFocusScopeNode();
    final menu = useMemoized(MenuController.new);
    final motion = useAnimationController(
      duration: const Duration(milliseconds: 280),
      reverseDuration: const Duration(milliseconds: 210),
    );
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final current = ModalRoute.isCurrentOf(context);
    useEffect(() {
      // A shortcut can cover the reader without an outside click.
      if (current == false && menu.isOpen) menu.close();
      return null;
    }, [current]);

    return RawMenuAnchor(
      controller: menu,
      childFocusNode: focus,
      onOpenRequested: (_, show) {
        // Reversing a dismissal keeps the same overlay and focused controls.
        if (menu.isOpen) {
          panelFocus.requestFocus();
        } else {
          show();
        }
        if (reduceMotion) {
          motion.value = 1;
        } else {
          motion.forward();
        }
      },
      onCloseRequested: (hide) {
        // Release keyboard input before the closing animation runs.
        if (current != false && panelFocus.hasFocus) focus.requestFocus();
        if (reduceMotion || current == false) {
          motion.value = 0;
          hide();
        } else if (motion.isForwardOrCompleted) {
          motion.reverse().whenComplete(hide);
        }
      },
      overlayBuilder: (context, info) => _ExpandingPanel(
        info: info,
        motion: motion,
        width: panelWidth,
        icon: icon,
        onDismiss: menu.close,
        child: FocusScope(node: panelFocus, child: panel),
      ),
      builder: (context, controller, _) {
        final expanded = controller.isOpen;
        final button = Tooltip(
          message: label,
          waitDuration: const Duration(milliseconds: 500),
          excludeFromSemantics: true,
          child: OutlinedButton(
            focusNode: focus,
            onPressed: () => motion.isForwardOrCompleted ? menu.close() : menu.open(),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(44, 38),
              padding: EdgeInsets.zero,
            ),
            child: Semantics(
              label: label,
              expanded: expanded,
              child: expanded ? const Icon(Icons.keyboard_arrow_down_rounded, size: 20) : icon,
            ),
          ),
        );
        // Keep the menu and tooltip on separate accessibility nodes on Windows.
        // https://github.com/flutter/flutter/issues/182444
        return Semantics(
          container: true,
          child: TooltipVisibility(
            visible: !expanded,
            child: AnimatedBuilder(
              animation: motion,
              builder: (context, child) => Opacity(
                alwaysIncludeSemantics: true,
                opacity: expanded ? _returnKey.transform(motion.value) : 1,
                child: child,
              ),
              child: button,
            ),
          ),
        );
      },
    );
  }

  static const _returnKey = Interval(0.18, 0.62, curve: Curves.easeOut);
}

class _ExpandingPanel extends StatelessWidget {
  const _ExpandingPanel({
    required this.info,
    required this.motion,
    required this.width,
    required this.icon,
    required this.onDismiss,
    required this.child,
  });

  final RawMenuOverlayInfo info;
  final Animation<double> motion;
  final double width;
  final Icon icon;
  final VoidCallback onDismiss;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final anchor = info.anchorRect;
    final overlay = info.overlaySize;
    const margin = 12.0;
    final targetWidth = math.min(width, overlay.width - 2 * margin);
    final left = (anchor.center.dx - targetWidth / 2).clamp(
      margin,
      overlay.width - targetWidth - margin,
    );
    final start = StreamKitTheme.keyDecoration(context, const {});
    final end = BoxDecoration(
      borderRadius: StreamKitTheme.panelRadius,
      border: Border.all(color: context.colors.outlineVariant),
    );
    const shadow = [
      BoxShadow(color: Color(0x24000000), offset: Offset(0, 5), blurRadius: 16),
      BoxShadow(color: Color(0x13000000), offset: Offset(0, 1), blurRadius: 3),
    ];
    return AnimatedBuilder(
      animation: motion,
      child: Material(
        type: MaterialType.transparency,
        child: SizedBox(width: targetWidth, child: child),
      ),
      builder: (context, contents) {
        // Clear adjacent keys before opening out horizontally.
        final t = motion.value;
        final lift = const Interval(0, 0.62, curve: Curves.easeOutCubic).transform(t);
        final grow = const Interval(0.08, 1, curve: Curves.fastOutSlowIn).transform(t);
        final scale = lerpDouble(anchor.width / targetWidth, 1, grow)!;
        final shape = BoxDecoration.lerp(start, end, grow)!;
        final surface = Container(
          // The gloss is translucent. Fade it over an opaque base.
          decoration: BoxDecoration(
            color: Color.lerp(
              context.colors.surfaceContainerHigh,
              context.colors.surfaceContainer,
              grow,
            ),
            borderRadius: shape.borderRadius,
            boxShadow: BoxShadow.lerpList(null, shadow, lift),
          ),
          foregroundDecoration: shape,
          clipBehavior: Clip.antiAlias,
          child: Stack(
            alignment: Alignment.center,
            children: [
              _reveal(contents!, scale, grow),
              if (t < _fadeIcon.end)
                Positioned.fill(
                  child: ExcludeSemantics(
                    child: Opacity(
                      opacity: 1 - _fadeIcon.transform(t),
                      child: Center(child: icon),
                    ),
                  ),
                ),
            ],
          ),
        );
        return Positioned(
          left: lerpDouble(anchor.left, left, grow),
          bottom: overlay.height - anchor.bottom + (anchor.height + 10) * lift,
          child: TapRegion(
            groupId: info.tapRegionGroupId,
            onTapOutside: (_) => onDismiss(),
            child: IgnorePointer(ignoring: lift < 0.5, child: surface),
          ),
        );
      },
    );
  }

  static const _fadeIcon = Interval(0.16, 0.43);

  // Keep labels at their final layout width, even at 200% text size. Scale
  // them with the surface while it grows from key height to content height.
  Widget _reveal(Widget contents, double scale, double grow) {
    final opacity = const Interval(0.33, 0.84, curve: Curves.easeOut).transform(motion.value);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: info.anchorRect.height * (1 - grow) / 2),
      child: Align(
        widthFactor: scale,
        heightFactor: grow,
        child: IgnorePointer(
          ignoring: !motion.isForwardOrCompleted || opacity < 0.8,
          child: Opacity(
            opacity: opacity,
            child: Transform.scale(scale: scale, child: contents),
          ),
        ),
      ),
    );
  }
}
