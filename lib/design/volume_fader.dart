import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

import '../l10n/l10n.dart';
import 'slider_cap.dart';
import 'streamkit_theme.dart';

/// A linear 0–100 control. The clickable scale and the thumb share one
/// coordinate system, including the half-thumb inset at either end.
class VolumeFader extends HookWidget {
  const VolumeFader({
    super.key,
    required this.value,
    required this.onChanged,
    this.autofocus = false,
  }) : assert(value >= 0 && value <= 100);

  final bool autofocus;

  static const _handle = Size(22, 30);
  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final focus = useFocusNode(debugLabel: 'Volume');
    final focused = useState(false);
    final hovered = useState(false);
    final current = useRef(value)..value = value;

    void set(double next) {
      final level = next.clamp(0.0, 100.0).roundToDouble();
      if (current.value == level) return;
      current.value = level;
      onChanged(level);
    }

    void step(double delta) => set(current.value + delta);

    final grabOffset = useRef(0.0);
    final fineOrigin = useRef(0.0);
    void scroll(PointerSignalEvent event) {
      if (event is! PointerScrollEvent || event.scrollDelta.dy == 0) return;
      GestureBinding.instance.pointerSignalResolver.register(event, (_) {
        step(event.scrollDelta.dy < 0 ? 2 : -2);
      });
    }

    return Semantics(
      slider: true,
      label: context.l10n.speechVolume,
      value: '${value.round()}%',
      onIncrease: () => step(1),
      onDecrease: () => step(-1),
      increasedValue: '${math.min(100, value.round() + 1)}%',
      decreasedValue: '${math.max(0, value.round() - 1)}%',
      child: CallbackShortcuts(
        bindings: {
          for (final key in [LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.arrowUp])
            SingleActivator(key): () => step(1),
          for (final key in [LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.arrowDown])
            SingleActivator(key): () => step(-1),
          const SingleActivator(LogicalKeyboardKey.pageUp): () => step(10),
          const SingleActivator(LogicalKeyboardKey.pageDown): () => step(-10),
          const SingleActivator(LogicalKeyboardKey.home): () => set(0),
          const SingleActivator(LogicalKeyboardKey.end): () => set(100),
        },
        child: FocusableActionDetector(
          focusNode: focus,
          autofocus: autofocus,
          onShowFocusHighlight: (show) => focused.value = show,
          onShowHoverHighlight: (show) => hovered.value = show,
          mouseCursor: SystemMouseCursors.resizeLeftRight,
          child: SizedBox(
            height: 48,
            child: LayoutBuilder(
              builder: (context, box) {
                final inset = _handle.width / 2;
                final width = math.max(1.0, box.maxWidth - 2 * inset);
                final left = width * value / 100;
                double position(double x) => (x - inset) / width * 100;

                return Listener(
                  onPointerSignal: scroll,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    dragStartBehavior: DragStartBehavior.down,
                    onTapDown: (_) => focus.requestFocus(),
                    onTapUp: (event) => set(position(event.localPosition.dx)),
                    onHorizontalDragStart: (event) {
                      focus.requestFocus();
                      final x = event.localPosition.dx;
                      final offset = x - (left + inset);
                      grabOffset.value = offset.abs() <= inset ? offset : 0;
                      fineOrigin.value = x;
                      if (!HardwareKeyboard.instance.isShiftPressed) {
                        set(position(x - grabOffset.value));
                      }
                    },
                    onHorizontalDragUpdate: (event) {
                      final x = event.localPosition.dx;
                      if (HardwareKeyboard.instance.isShiftPressed) {
                        final steps = ((x - fineOrigin.value) / 8).truncate();
                        fineOrigin.value += steps * 8;
                        step(steps.toDouble());
                        grabOffset.value = x - inset - width * current.value / 100;
                      } else {
                        set(position(x - grabOffset.value));
                        fineOrigin.value = x;
                      }
                    },
                    child: Stack(
                      alignment: Alignment.centerLeft,
                      children: [
                        Positioned.fill(
                          left: inset,
                          right: inset,
                          child: CustomPaint(
                            painter: _Scale(
                              value / 100,
                              context.colors.outline,
                              context.colors.surfaceContainerLow,
                              context.colors.primary,
                              focused.value ? context.colors.onSurfaceVariant : null,
                            ),
                          ),
                        ),
                        Positioned(
                          left: left,
                          child: SliderCap(
                            size: _handle,
                            color: hovered.value
                                ? const Color(0xFFFFDC76)
                                : StreamKitColors.butter,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Scale extends CustomPainter {
  const _Scale(this.level, this.tick, this.track, this.fill, this.focus);
  final double level;
  final Color tick;
  final Color track;
  final Color fill;
  final Color? focus;

  @override
  void paint(Canvas canvas, Size size) {
    final marker = Paint()..color = tick;
    final mid = size.height / 2;
    for (var i = 0; i <= 20; i++) {
      final x = i * size.width / 20;
      final length = i % 5 == 0 ? 7.0 : 3.0;
      for (final side in [-1, 1]) {
        canvas.drawLine(
          Offset(x, mid + side * 8),
          Offset(x, mid + side * (8 + length)),
          marker,
        );
      }
    }
    final rail = RRect.fromLTRBR(
      -3,
      mid - 4,
      size.width + 3,
      mid + 4,
      const Radius.circular(4),
    );
    canvas.drawRRect(rail, Paint()..color = track);
    if (level > 0) {
      canvas.drawRRect(
        RRect.fromLTRBR(-2, mid - 3, size.width * level, mid + 3, const Radius.circular(3)),
        Paint()..color = fill,
      );
    }
    // Mark the focused grip on the scale, including at either end of the rail.
    if (focus case final color?) {
      final guide = Paint()
        ..color = color
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 2;
      final x = size.width * level;
      for (final y in [mid - 20, mid + 20]) {
        canvas.drawLine(Offset(x - 5, y), Offset(x + 5, y), guide);
      }
    }
  }

  @override
  bool shouldRepaint(_Scale old) =>
      old.level != level ||
      old.tick != tick ||
      old.track != track ||
      old.fill != fill ||
      old.focus != focus;
}
