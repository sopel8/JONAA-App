import 'package:flutter/material.dart';

/// TODO(Airidas): your design system goes here (plan A2). Kept minimal so
/// the screens below have something consistent to use.
abstract final class AppTheme {
  static const seed = Color(0xFF1E88E5); // water blue

  static ThemeData light() => ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: seed),
      );

  static ThemeData dark() => ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark),
      );
}

/// Spacing constants (4/8/12/16/24).
abstract final class Gap {
  static const xs = 4.0;
  static const s = 8.0;
  static const m = 12.0;
  static const l = 16.0;
  static const xl = 24.0;
}
