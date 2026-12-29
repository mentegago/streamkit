import 'package:flutter/material.dart';

/// Tactile handle shared by switches and the horizontal volume fader.
class SliderCap extends StatelessWidget {
  const SliderCap({super.key, required this.color, required this.size}) : _switch = false;
  const SliderCap.switchThumb({super.key})
    : color = Colors.white,
      size = const Size(23, 20),
      _switch = true;

  final bool _switch;
  final Color color;
  final Size size;

  @override
  Widget build(BuildContext context) {
    final highContrast = MediaQuery.highContrastOf(context);
    final grip = _switch ? const Color(0x38000000) : const Color(0x62000000);
    return Container(
      width: size.width,
      height: size.height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(5),
        color: _switch ? color : null,
        gradient: _switch
            ? null
            : LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color.lerp(color, Colors.white, 0.42)!,
                  color,
                  Color.lerp(color, Colors.black, 0.22)!,
                ],
                stops: const [0, 0.58, 1],
              ),
        boxShadow: [
          if (highContrast)
            const BoxShadow(color: Colors.black, spreadRadius: 1)
          else if (_switch)
            const BoxShadow(color: Color(0x20000000), spreadRadius: 0.75),
          BoxShadow(
            color: _switch ? const Color(0x38000000) : const Color(0x70000000),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 2,
        children: [
          for (var i = 0; i < 3; i++)
            ColoredBox(
              color: highContrast ? const Color(0x99000000) : grip,
              child: SizedBox(height: size.height * 0.45, width: 1),
            ),
        ],
      ),
    );
  }
}
