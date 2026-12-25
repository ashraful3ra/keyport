import 'package:flutter/material.dart';

/// KeyPort's colors, the same as the desktop app.
class Tone {
  static const c950 = Color(0xFF080B12);
  static const c900 = Color(0xFF0B0F17);
  static const c850 = Color(0xFF0F141E);
  static const c800 = Color(0xFF131926);
  static const c750 = Color(0xFF182030);
  static const c700 = Color(0xFF1D2638);
  static const c600 = Color(0xFF273248);
  static const c500 = Color(0xFF36435D);
  static const c400 = Color(0xFF5B6882);
  static const c300 = Color(0xFF8A95AB);
  static const c200 = Color(0xFFB8C1D3);
  static const c100 = Color(0xFFE4E9F2);
}

class Brand {
  static const c300 = Color(0xFF7EF0DC);
  static const c400 = Color(0xFF3EE3C8);
  static const c500 = Color(0xFF17C8AE);
  static const c600 = Color(0xFF0EA592);
}

const danger = Color(0xFFF7768E);

/// The palette used for hosts that have no color of their own.
const hostColors = [
  Color(0xFF3EE3C8),
  Color(0xFF6AA8FF),
  Color(0xFFC29BFF),
  Color(0xFFF472B6),
  Color(0xFFFB923C),
  Color(0xFFF5C776),
  Color(0xFF5EE6A8),
  Color(0xFFF7768E),
  Color(0xFF94A3B8),
];

Color colorFor(String seed, [String? chosen]) {
  final parsed = parseHex(chosen);
  if (parsed != null) return parsed;
  var h = 0;
  for (final c in seed.codeUnits) {
    h = (h * 31 + c) & 0xFFFFFFFF;
  }
  return hostColors[h % hostColors.length];
}

Color? parseHex(String? hex) {
  if (hex == null || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(hex)) return null;
  return Color(0xFF000000 | int.parse(hex.substring(1), radix: 16));
}

String toHex(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

ThemeData buildTheme() {
  final scheme = const ColorScheme.dark(
    primary: Brand.c400,
    onPrimary: Tone.c950,
    secondary: Brand.c500,
    surface: Tone.c900,
    onSurface: Tone.c100,
    error: danger,
    outline: Tone.c600,
    outlineVariant: Tone.c700,
    surfaceContainerHighest: Tone.c750,
    surfaceContainerHigh: Tone.c800,
    surfaceContainer: Tone.c850,
    surfaceContainerLow: Tone.c900,
  );
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: const BorderSide(color: Tone.c600),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: Tone.c900,
    canvasColor: Tone.c900,
    dividerColor: Tone.c700,
    appBarTheme: const AppBarTheme(
      backgroundColor: Tone.c900,
      foregroundColor: Tone.c100,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: Tone.c100,
        fontSize: 20,
        fontWeight: FontWeight.w700,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Tone.c850,
      hintStyle: const TextStyle(color: Tone.c400),
      labelStyle: const TextStyle(color: Tone.c300),
      floatingLabelStyle: const TextStyle(color: Brand.c400),
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: const BorderSide(color: Brand.c500, width: 1.5),
      ),
      errorBorder: border.copyWith(borderSide: const BorderSide(color: danger)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Brand.c500,
        foregroundColor: Tone.c950,
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Tone.c100,
        side: const BorderSide(color: Tone.c600),
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: Brand.c400),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Tone.c850,
      indicatorColor: Brand.c500.withValues(alpha: .18),
      surfaceTintColor: Colors.transparent,
      height: 66,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: s.contains(WidgetState.selected) ? Brand.c300 : Tone.c300,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          color: s.contains(WidgetState.selected) ? Brand.c300 : Tone.c300,
        ),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Tone.c850,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: Tone.c600,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Tone.c800,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: Tone.c750,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Tone.c600),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: Tone.c700,
      contentTextStyle: const TextStyle(color: Tone.c100),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Colors.white : Tone.c300,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Brand.c500 : Tone.c700,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (s) =>
            s.contains(WidgetState.selected) ? Colors.transparent : Tone.c600,
      ),
      thumbIcon: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? const Icon(Icons.check_rounded, size: 16, color: Brand.c600)
            : null,
      ),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: Brand.c400,
      inactiveTrackColor: Tone.c600,
      thumbColor: Colors.white,
      overlayColor: Brand.c400.withValues(alpha: .15),
      trackHeight: 4,
      tickMarkShape: SliderTickMarkShape.noTickMark,
      showValueIndicator: ShowValueIndicator.never,
      year2023: false,
    ),
    listTileTheme: const ListTileThemeData(
      iconColor: Tone.c300,
      textColor: Tone.c100,
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: FadeForwardsPageTransitionsBuilder()},
    ),
  );
}
