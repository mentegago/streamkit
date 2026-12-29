import 'package:bitsdojo_window/bitsdojo_window.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_brand.dart';
import '../app_version.dart';
import '../design/streamkit_mark.dart';
import '../design/streamkit_theme.dart';
import '../l10n/l10n.dart';
import '../services/settings_controller.dart';

/// Persistent window chrome, outside the navigator so it cannot cover page
/// content or be duplicated during transitions.
class DesktopFrame extends StatelessWidget {
  const DesktopFrame({super.key, required this.onClose, required this.child});

  final Widget child;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final dark = context.colors.brightness == Brightness.dark;
    final failed = context.select<SettingsController, bool>((s) => s.saveFailed);
    return Material(
      color: context.colors.surface,
      child: Ink(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(-0.25, -1.65),
            radius: 1.92,
            colors: dark
                ? const [Color(0xFF303034), Color(0xFF1D1E22), Color(0xFF131418)]
                : const [Color(0xFFFFFEFA), Color(0xFFEDEBE4), Color(0xFFDBD9D2)],
          ),
        ),
        child: Column(
          children: [
            _TitleBar(onClose: onClose),
            if (failed)
              ColoredBox(
                color: context.colors.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          context.l10n.saveFailed,
                          style: TextStyle(color: context.colors.onErrorContainer),
                        ),
                      ),
                      TextButton(
                        onPressed: context.read<SettingsController>().retrySave,
                        child: Text(context.l10n.retry),
                      ),
                    ],
                  ),
                ),
              ),
            // Route barriers should only hide earlier pages from screen readers.
            // The caption and save error stay visible above every route.
            Expanded(child: Semantics(container: true, child: child)),
          ],
        ),
      ),
    );
  }
}

class _TitleBar extends StatelessWidget {
  const _TitleBar({required this.onClose});
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: StreamKitTheme.windowBarHeight,
    child: Row(
      children: [
        Expanded(
          // Expose the name and version together, without treating window
          // dragging as scrolling the page.
          child: Semantics(
            container: true,
            excludeSemantics: true,
            label: AppBrand.name,
            value: 'v$appDisplayVersion',
            child: MoveWindow(
              child: Padding(
                padding: const EdgeInsets.only(left: StreamKitTheme.windowInset, right: 12),
                child: Row(
                  children: [
                    const Flexible(child: ReaderWordmark()),
                    const SizedBox(width: 14),
                    Text(
                      'v$appDisplayVersion',
                      style: context.mono.copyWith(
                        fontSize: 11,
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        _CaptionButton(context.l10n.minimize, Icons.remove, () => appWindow.minimize()),
        _CaptionButton(
          context.l10n.maximizeRestore,
          Icons.crop_square,
          () => appWindow.maximizeOrRestore(),
        ),
        _CaptionButton(context.l10n.close, Icons.close, onClose, close: true),
        const SizedBox(width: 8),
      ],
    ),
  );
}

class _CaptionButton extends StatelessWidget {
  const _CaptionButton(this.label, this.icon, this.onPressed, {this.close = false});
  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final bool close;

  @override
  Widget build(BuildContext context) => IconButton(
    onPressed: onPressed,
    style: IconButton.styleFrom(
      fixedSize: const Size(46, 46),
      shape: const RoundedRectangleBorder(),
      hoverColor: close ? context.colors.errorContainer : context.colors.surfaceContainerHigh,
      foregroundColor: context.colors.onSurfaceVariant,
    ),
    icon: Icon(icon, size: 16, semanticLabel: label),
  );
}
