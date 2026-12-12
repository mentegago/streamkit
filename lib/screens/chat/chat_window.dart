// Flutter 3.50.3 exposes desktop windows through its experimental API.
// Keep these imports isolated, as in Flutter's examples/multiple_windows.
// ignore_for_file: implementation_imports, invalid_use_of_internal_member

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/src/foundation/_features.dart' as features;
import 'package:flutter/src/widgets/_window.dart' as desktop;
import 'package:provider/provider.dart';
import '../../services/sources/source_manager.dart';
import 'chat_view.dart';

// The binding chooses the platform windowing owner during initialization.
void enableChatWindowing() {
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    features.isWindowingEnabled = true;
  }
}

class ChatWindowButton extends StatefulWidget {
  const ChatWindowButton({super.key});

  @override
  State<ChatWindowButton> createState() => _ChatWindowButtonState();
}

class _ChatWindowButtonState extends State<ChatWindowButton>
    with desktop.WindowControllerDelegate {
  desktop.WindowController? _controller;

  void _open() {
    final existing = _controller;
    if (existing != null) {
      existing.activate();
      return;
    }
    final controller = desktop.WindowController(
      size: const Size(460, 640),
      constraints: const BoxConstraints(minWidth: 320, minHeight: 240),
      title: 'StreamKit Chat View',
      delegate: this,
    );
    setState(() => _controller = controller);
  }

  @override
  void onWindowDestroyed() {
    final controller = _controller;
    if (controller == null) return;
    setState(() => _controller = null);
    WidgetsBinding.instance.addPostFrameCallback((_) => controller.dispose());
  }

  @override
  void dispose() {
    final controller = _controller;
    _controller = null;
    controller?.destroy();
    controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final theme = Theme.of(context);
    return ViewAnchor(
      view: controller == null
          ? null
          : desktop.Window(
              key: ObjectKey(controller),
              controller: controller,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: theme,
                home: ChatView(history: context.read<SourceManager>().history),
              ),
            ),
      child: IconButton(
        onPressed: _open,
        tooltip: 'Chat View',
        color: theme.colorScheme.onSurface,
        iconSize: 20,
        style: IconButton.styleFrom(fixedSize: const Size.square(48)),
        icon: const Icon(Icons.forum_outlined),
      ),
    );
  }
}
