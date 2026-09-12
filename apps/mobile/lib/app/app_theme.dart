import 'package:flutter/material.dart';

/// Restrained surface: white and light gray with a navy accent. Status colors
/// stay muted and are never the only carrier of meaning (§53 accessibility).
abstract final class AppTheme {
  static const navy = Color(0xFF14304F);
  static const _surface = Color(0xFFFFFFFF);
  static const _surfaceMuted = Color(0xFFF4F5F7);

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(seedColor: navy, surface: _surface);
    return ThemeData(
      colorScheme: scheme,
      scaffoldBackgroundColor: _surfaceMuted,
      appBarTheme: const AppBarTheme(
        backgroundColor: _surface,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: _surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      inputDecorationTheme: const InputDecorationTheme(
        filled: true,
        fillColor: _surface,
      ),
      listTileTheme: const ListTileThemeData(minVerticalPadding: 12),
    );
  }
}
