import 'package:flutter/material.dart';

import 'streamkit_theme.dart';

/// The command and the navigation panel share a surface. The route owns the
/// clock so backing out partway reverses the same motion.
class SettingsRoute extends PageRouteBuilder<void> {
  SettingsRoute({required Widget child, required bool reduceMotion})
    : super(
        transitionDuration: reduceMotion ? Duration.zero : const Duration(milliseconds: 360),
        reverseTransitionDuration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 280),
        pageBuilder: (_, _, _) => child,
      );

  // Keep both pages in phase with the Hero, including interrupted pushes.
  late final CurvedAnimation _progress;

  @override
  void install() {
    super.install();
    _progress = CurvedAnimation(
      // The route reports 100% while Flutter measures its Hero offstage.
      // Follow the actual clock so the reader stays visible for that frame.
      parent: controller!.view,
      curve: Curves.fastOutSlowIn,
      reverseCurve: Curves.fastOutSlowIn.flipped,
    );
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  @override
  DelegatedTransitionBuilder get delegatedTransition => _reader;

  Widget _reader(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondary,
    bool allowSnapshotting,
    Widget? child,
  ) {
    final leave = const Interval(0, 0.36, curve: Curves.easeOut).transform(_progress.value);
    return Opacity(
      opacity: 1 - leave,
      child: Transform.scale(
        scale: 1 - leave * 0.04,
        alignment: Alignment.bottomCenter,
        child: child,
      ),
    );
  }
}

enum SettingsEntrance {
  compactNavigation(0.12, Offset(0, -10)),
  compactPane(0.26, Offset(0, 16)),
  pane(0.48, Offset(22, 10));

  const SettingsEntrance(this.start, this.offset);
  final double start;
  final Offset offset;

  Widget wrap(BuildContext context, Widget child) {
    final route = ModalRoute.of(context);
    if (route is! SettingsRoute) return child;
    final animation = route._progress;
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final t = Interval(start, 1, curve: Curves.easeOutCubic).transform(animation.value);
        return IgnorePointer(
          ignoring: t == 0,
          child: Opacity(
            opacity: t,
            child: Transform.translate(offset: offset * (1 - t), child: child),
          ),
        );
      },
    );
  }
}

/// Leave the command and the complete panel at their natural sizes. The same
/// rounded surface expands around the panel without reflowing its contents.
class SettingsSurface extends StatelessWidget {
  const SettingsSurface.command({super.key, required this.child}) : _panel = false;
  const SettingsSurface.panel({super.key, required this.child}) : _panel = true;

  final Widget child;
  final bool _panel;
  static final _tag = Object();

  @override
  Widget build(BuildContext context) {
    final motion = !MediaQuery.disableAnimationsOf(context);
    if (!_panel) {
      return motion ? Hero(tag: _tag, createRectTween: _bounds, child: child) : child;
    }

    final end = BoxDecoration(
      color: context.colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: context.colors.outlineVariant),
    );
    final contents = Padding(padding: const EdgeInsets.all(1), child: child);
    final panel = DecoratedBox(decoration: end, child: contents);
    if (!motion) return panel;
    // The Hero flies in the navigator overlay, outside the route's scroll storage.
    final storage = PageStorage.of(context);
    return LayoutBuilder(
      builder: (context, constraints) => Hero(
        tag: _tag,
        createRectTween: _bounds,
        flightShuttleBuilder: (context, animation, direction, from, to) {
          final trigger = direction == HeroFlightDirection.push ? from : to;
          final command = (trigger.widget as Hero).child;
          return _flight(
            context,
            animation,
            constraints.biggest,
            command,
            end,
            PageStorage(bucket: storage, child: contents),
          );
        },
        child: panel,
      ),
    );
  }

  static RectTween _bounds(Rect? begin, Rect? end) => _PanelBounds(begin: begin!, end: end!);

  static Widget _flight(
    BuildContext context,
    Animation<double> animation,
    Size size,
    Widget command,
    BoxDecoration end,
    Widget sidebar,
  ) {
    final start = BoxDecoration(
      color: context.colors.surfaceContainerHigh,
      borderRadius: StreamKitTheme.controlRadius,
      border: Border.all(color: context.colors.outline),
    );
    final flight = AnimatedBuilder(
      animation: animation,
      child: FittedBox(
        fit: BoxFit.fitWidth,
        alignment: Alignment.topCenter,
        child: SizedBox.fromSize(
          size: size,
          child: RepaintBoundary(child: sidebar),
        ),
      ),
      builder: (context, contents) {
        final t = animation.value;
        final shape = BoxDecoration.lerp(start, end, t)!;
        return ClipRRect(
          borderRadius: shape.borderRadius!,
          child: DecoratedBox(
            decoration: shape,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (t > _reveal.begin) _revealRows(t, contents!),
                if (t < _hideCommand.end)
                  Opacity(opacity: 1 - _hideCommand.transform(t), child: command),
              ],
            ),
          ),
        );
      },
    );
    return ExcludeFocus(
      child: ExcludeSemantics(
        child: Material(type: MaterialType.transparency, child: flight),
      ),
    );
  }

  static const _hideCommand = Interval(0, 0.17);
  static const _reveal = Interval(0.12, 0.80, curve: Curves.easeOutCubic);

  // Fade the lower rows at the moving edge instead of cutting through labels.
  static Widget _revealRows(double t, Widget contents) => ShaderMask(
    blendMode: BlendMode.dstIn,
    shaderCallback: (bounds) => LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Colors.white.withValues(alpha: _reveal.transform(t)),
        Colors.transparent,
      ],
      stops: [1 - (1 - t) * 0.48, 1],
    ).createShader(bounds),
    child: contents,
  );
}

// Let the surface move aside before the controls on the right come into view.
class _PanelBounds extends RectTween {
  _PanelBounds({required super.begin, required super.end});

  @override
  Rect lerp(double t) {
    final expanding = begin!.height < end!.height;
    final horizontal = expanding
        ? Curves.easeOutCubic.transform(t)
        : Curves.easeOutCubic.flipped.transform(t);
    final x = Rect.lerp(begin, end, horizontal)!;
    final vertical = expanding ? Curves.easeOut.transform(t) : Curves.easeIn.transform(t);
    final y = Rect.lerp(begin, end, vertical)!;
    return Rect.fromLTRB(x.left, y.top, x.right, y.bottom);
  }
}
