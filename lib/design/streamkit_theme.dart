import 'package:flutter/material.dart';

/// Use ColorScheme for ordinary surfaces/text. Only app-specific roles live here.
@immutable
class StreamKitColors extends ThemeExtension<StreamKitColors> {
  const StreamKitColors({
    required this.connected,
    required this.caution,
    required this.twitch,
    required this.youtube,
    required this.activeTrack,
    required this.inactiveTrack,
  });

  static const butter = Color(0xFFFFD35A);
  static const ink = Color(0xFF19180F);
  static const twitchFill = Color(0xFF7228D9);
  static const youtubeFill = Color(0xFFC01F30);
  static const dark = StreamKitColors(
    connected: Color(0xFF64E4B5),
    caution: Color(0xFFFFBE79),
    twitch: Color(0xFFBC9BFF),
    youtube: Color(0xFFFF787F),
    activeTrack: butter,
    inactiveTrack: Color(0xFF55575F),
  );
  static const light = StreamKitColors(
    connected: Color(0xFF006B4D),
    caution: Color(0xFF8E4D00),
    twitch: twitchFill,
    youtube: youtubeFill,
    activeTrack: Color(0xFFF5BB29),
    inactiveTrack: Color(0xFFC1C3C9),
  );

  final Color connected;
  final Color caution;
  final Color twitch;
  final Color youtube;
  final Color activeTrack;
  final Color inactiveTrack;

  @override
  StreamKitColors copyWith({
    Color? connected,
    Color? caution,
    Color? twitch,
    Color? youtube,
    Color? activeTrack,
    Color? inactiveTrack,
  }) => StreamKitColors(
    connected: connected ?? this.connected,
    caution: caution ?? this.caution,
    twitch: twitch ?? this.twitch,
    youtube: youtube ?? this.youtube,
    activeTrack: activeTrack ?? this.activeTrack,
    inactiveTrack: inactiveTrack ?? this.inactiveTrack,
  );

  @override
  StreamKitColors lerp(StreamKitColors? other, double t) {
    if (other == null) return this;
    return StreamKitColors(
      connected: Color.lerp(connected, other.connected, t)!,
      caution: Color.lerp(caution, other.caution, t)!,
      twitch: Color.lerp(twitch, other.twitch, t)!,
      youtube: Color.lerp(youtube, other.youtube, t)!,
      activeTrack: Color.lerp(activeTrack, other.activeTrack, t)!,
      inactiveTrack: Color.lerp(inactiveTrack, other.inactiveTrack, t)!,
    );
  }
}

extension StreamKitThemeContext on BuildContext {
  bool get usesLargeText => MediaQuery.textScalerOf(this).scale(14) > 18;
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get type => Theme.of(this).textTheme;
  StreamKitColors get accents => Theme.of(this).extension<StreamKitColors>()!;
  TextStyle get caption => type.bodySmall!.copyWith(color: colors.onSurfaceVariant);
  TextStyle get mono => type.labelMedium!.copyWith(
    fontFamily: 'Cascadia Mono',
    fontFamilyFallback: const ['Consolas', 'monospace'],
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}

abstract final class StreamKitTheme {
  static final dark = _build(
    const ColorScheme.dark(
      surface: Color(0xFF1A1B1F),
      surfaceContainerLow: Color(0xFF141518),
      surfaceContainer: Color(0xFF202125),
      surfaceContainerHigh: Color(0xFF35363B),
      surfaceContainerHighest: Color(0xFF3C3E44),
      onSurface: Color(0xFFF6F6F8),
      onSurfaceVariant: Color(0xFFBCBDC6),
      outlineVariant: Color(0xFF35363B),
      outline: Color(0xFF646B79),
      primary: StreamKitColors.butter,
      onPrimary: StreamKitColors.ink,
      primaryContainer: Color(0xFF393329),
      onPrimaryContainer: Color(0xFFFFDF7A),
      error: Color(0xFFFF8A91),
      errorContainer: Color(0xFF42252A),
      onErrorContainer: Color(0xFFFFC3C7),
    ),
  );

  static final light = _build(
    const ColorScheme.light(
      surface: Color(0xFFEFEDE7),
      surfaceContainerLow: Color(0xFFE5E3DD),
      surfaceContainer: Color(0xFFFFFFFF),
      surfaceContainerHigh: Color(0xFFFCFBF7),
      surfaceContainerHighest: Color(0xFFE3E4DF),
      onSurface: Color(0xFF191B20),
      onSurfaceVariant: Color(0xFF555B67),
      outlineVariant: Color(0xFFD2D1CB),
      outline: Color(0xFF777D86),
      primary: Color(0xFF775200),
      onPrimary: Colors.white,
      primaryContainer: Color(0xFFFFECB3),
      onPrimaryContainer: Color(0xFF624100),
      error: Color(0xFFB82137),
      errorContainer: Color(0xFFFFE8EA),
      onErrorContainer: Color(0xFF78172A),
    ),
  );

  // Balance the title and output bars so the reader stays centered.
  static const windowInset = 24.0;
  static const brandHeight = 24.0;
  static const windowBarHeight = windowInset * 2 + brandHeight;
  static const controlRadius = BorderRadius.all(Radius.circular(10));
  static const panelRadius = BorderRadius.all(Radius.circular(14));
  static const _control = RoundedRectangleBorder(borderRadius: controlRadius);

  static BoxDecoration keyDecoration(BuildContext context, Set<WidgetState> states) {
    final pressed = states.contains(WidgetState.pressed);
    final focused = states.contains(WidgetState.focused);
    final hovered = states.contains(WidgetState.hovered);
    return BoxDecoration(
      borderRadius: controlRadius,
      border: Border.all(color: focused ? context.colors.onSurface : const Color(0x30FFFFFF)),
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: pressed
            ? const [Color(0x32000000), Color(0x0A000000)]
            : [
                hovered ? const Color(0x38FFFFFF) : const Color(0x1DFFFFFF),
                hovered ? const Color(0x08FFFFFF) : const Color(0x07000000),
                const Color(0x26000000),
              ],
        stops: pressed ? null : const [0, 0.88, 1],
      ),
    );
  }

  // Commands travel on press. A selection must never move or add the
  // decoration's border thickness to its padding.
  static Widget _keyFace(BuildContext context, Set<WidgetState> states, Widget? child) =>
      AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 75),
        decoration: keyDecoration(context, states),
        transform: Matrix4.translationValues(
          0,
          states.contains(WidgetState.pressed) ? 1 : 0,
          0,
        ),
        child: child,
      );

  static Widget selectionFace(BuildContext context, Set<WidgetState> states, Widget? child) =>
      DecoratedBox(decoration: keyDecoration(context, states), child: child);

  static ThemeData _build(ColorScheme colors) {
    final dark = colors.brightness == Brightness.dark;
    final base = ThemeData(
      colorScheme: colors,
      fontFamily: 'Space Grotesk',
      fontFamilyFallback: const ['Noto Sans JP', 'Yu Gothic UI', 'Segoe UI', 'Segoe UI Emoji'],
      scaffoldBackgroundColor: colors.surface,
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      splashFactory: NoSplash.splashFactory,
      extensions: [dark ? StreamKitColors.dark : StreamKitColors.light],
    );
    final type = base.textTheme;
    final panelShape = RoundedRectangleBorder(
      borderRadius: panelRadius,
      side: BorderSide(color: colors.outlineVariant),
    );
    OutlineInputBorder border(Color color, [double width = 1]) => OutlineInputBorder(
      borderRadius: controlRadius,
      borderSide: BorderSide(color: color, width: width),
    );
    const buttonSize = Size(72, 38);
    final label = type.labelLarge!.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
    );
    return base.copyWith(
      textTheme: type.copyWith(
        titleLarge: type.titleLarge!.copyWith(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.75,
        ),
        titleMedium: type.titleMedium!.copyWith(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.15,
        ),
        titleSmall: type.titleSmall!.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          letterSpacing: 0,
        ),
        bodyMedium: type.bodyMedium!.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          letterSpacing: 0,
        ),
        bodySmall: type.bodySmall!.copyWith(fontSize: 13, letterSpacing: 0.08),
        labelLarge: label,
      ),
      iconTheme: IconThemeData(color: colors.onSurfaceVariant, size: 20),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          iconSize: 19,
          minimumSize: const Size.square(36),
          shape: _control,
          foregroundColor: colors.onSurfaceVariant,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: _control,
          minimumSize: buttonSize,
          textStyle: label,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          foregroundColor: StreamKitColors.ink,
          backgroundColor: StreamKitColors.butter,
          elevation: 1,
          shadowColor: Colors.black,
          backgroundBuilder: _keyFace,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: _control,
          minimumSize: const Size(56, 38),
          textStyle: label,
          foregroundColor: colors.onSurface,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: _control,
          minimumSize: buttonSize,
          textStyle: label,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          foregroundColor: colors.onSurface,
          backgroundColor: colors.surfaceContainerHigh,
          side: BorderSide.none,
          elevation: 1,
          shadowColor: Colors.black,
          backgroundBuilder: _keyFace,
        ),
      ),
      dividerTheme: DividerThemeData(color: colors.outlineVariant, space: 1, thickness: 1),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        isDense: true,
        fillColor: colors.surface,
        hintStyle: type.bodyMedium!.copyWith(color: colors.onSurfaceVariant),
        labelStyle: type.bodyMedium!.copyWith(color: colors.onSurfaceVariant),
        helperStyle: type.bodySmall!.copyWith(color: colors.onSurfaceVariant),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        border: border(colors.outlineVariant),
        enabledBorder: border(colors.outline),
        focusedBorder: border(colors.primary, 1.5),
        errorBorder: border(colors.error),
        focusedErrorBorder: border(colors.error, 1.5),
        errorMaxLines: 3,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surfaceContainer,
        shape: panelShape,
        titleTextStyle: type.titleLarge!.copyWith(fontSize: 20, fontWeight: FontWeight.w700),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: colors.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        shape: panelShape,
        textStyle: type.bodyMedium,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: colors.onSurface,
        contentTextStyle: type.bodyMedium!.copyWith(color: colors.surface),
        behavior: SnackBarBehavior.floating,
        shape: _control,
      ),
    );
  }
}
