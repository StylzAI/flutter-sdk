import 'package:flutter/material.dart';

abstract final class StoreColors {
  static const jamun = Color(0xFF4B1B54);
  static const pink = Color(0xFFC2286B);
  static const lime = Color(0xFFD6E85C);
  static const lilac = Color(0xFFF5EFF8);
  static const ink = Color(0xFF26122B);
  static const inkMuted = Color(0xFF735F78);
  static const line = Color(0xFFE4D9E8);
}

abstract final class StoreFonts {
  static const heading = 'YoungSerif';
}

const _heading = TextStyle(
  fontFamily: StoreFonts.heading,
  fontWeight: FontWeight.w600,
  color: StoreColors.ink,
  height: 1.15,
);

final ThemeData storeTheme = ThemeData(
  colorScheme: ColorScheme.fromSeed(
    seedColor: StoreColors.jamun,
    primary: StoreColors.jamun,
    secondary: StoreColors.pink,
    secondaryContainer: StoreColors.lime,
    onSecondaryContainer: StoreColors.ink,
    surface: Colors.white,
    onSurface: StoreColors.ink,
    onSurfaceVariant: StoreColors.inkMuted,
    outlineVariant: StoreColors.line,
  ),
  textTheme: TextTheme(
    headlineMedium: _heading.copyWith(fontSize: 30),
    titleLarge: _heading.copyWith(fontSize: 22),
    titleMedium: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
    bodySmall: const TextStyle(fontSize: 13, color: StoreColors.inkMuted),
  ),
  appBarTheme: AppBarTheme(
    centerTitle: false,
    backgroundColor: Colors.white,
    scrolledUnderElevation: 0,
    titleTextStyle: _heading.copyWith(fontSize: 22),
  ),
  bottomSheetTheme: const BottomSheetThemeData(backgroundColor: Colors.white),
  navigationBarTheme: const NavigationBarThemeData(backgroundColor: StoreColors.lilac),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(
      minimumSize: const Size(64, 52),
      textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
    ),
  ),
  chipTheme: const ChipThemeData(
    showCheckmark: false,
    shape: StadiumBorder(),
    side: BorderSide(color: StoreColors.line),
    selectedColor: StoreColors.lime,
  ),
  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: StoreColors.lilac,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: BorderSide.none,
    ),
  ),
  snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
);
