import 'package:flutter/material.dart';

import 'constants.dart';

const kAccent = Color(0xFF6366F1);
const kAccentStrong = Color(0xFF4F46E5);
const kAccentSoft = Color(0xFFA5B4FC);
const kSurface = Color(0xFF0D0D12);
const kSheet = Color(0xFF181824);
const kDanger = Color(0xFFF87171);

/// Text colours that stay readable (WCAG AA) on [kSurface].
final kTextStrong = Colors.white.withValues(alpha: 0.92);
final kTextMuted = Colors.white.withValues(alpha: 0.68);
final kHairline = Colors.white.withValues(alpha: 0.10);

/// True when dark text and icons are needed on top of [c].
bool isLightColor(Color c) => c.computeLuminance() > 0.4;

ThemeData buildTheme() {
  final scheme = const ColorScheme.dark(
    primary: kAccent,
    onPrimary: Colors.white,
    secondary: Color(0xFFA855F7),
    surface: kSurface,
    onSurface: Colors.white,
  );
  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: BorderSide(color: c, width: w),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: kBackgroundColor,
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: kSheet,
      showDragHandle: true,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: kSheet,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: const Color(0xFF2A2A3A),
      contentTextStyle: const TextStyle(fontSize: 15, color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white.withValues(alpha: 0.05),
      hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.5)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: border(kHairline),
      enabledBorder: border(kHairline),
      focusedBorder: border(kAccentSoft, 2),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: kAccent,
      inactiveTrackColor: Colors.white.withValues(alpha: 0.14),
      thumbColor: Colors.white,
      trackHeight: 6,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: kAccentStrong,
        foregroundColor: Colors.white,
        minimumSize: const Size(64, 48),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: kAccentSoft,
        side: BorderSide(color: kAccent.withValues(alpha: 0.5)),
        minimumSize: const Size(64, 48),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: kAccentSoft,
        minimumSize: const Size(48, 48),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
  );
}
