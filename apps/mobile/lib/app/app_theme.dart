import 'package:flutter/material.dart';

/// «دفتر البيت» palette (docs/design, round 2). The bright orange of the
/// mock-ups is decoration only: text and buttons use [orange], a deeper shade
/// that keeps 4.5:1 against white, and status is never carried by colour alone.
abstract final class BaytiColors {
  static const orange = Color(0xFFCF4519);
  static const orangeBright = Color(0xFFEA5B2A);
  static const orangeSoft = Color(0xFFFBE7DE);
  static const ink = Color(0xFF141414);
  static const muted = Color(0xFF66665F);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceSoft = Color(0xFFF5F5F3);
  static const line = Color(0xFFE8E8E3);
  static const teal = Color(0xFF1A7560);
  static const tealSoft = Color(0xFFE4F1EC);
  static const blue = Color(0xFF2F6FDB);
  static const blueSoft = Color(0xFFE6EDFB);
}

abstract final class AppTheme {
  static const fontFamily = 'Almarai';

  /// Kept for the few surfaces that still ask for the old accent by name.
  static const navy = BaytiColors.ink;

  static ThemeData light() {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: BaytiColors.orange,
          surface: BaytiColors.surface,
        ).copyWith(
          primary: BaytiColors.orange,
          onPrimary: Colors.white,
          primaryContainer: BaytiColors.orangeSoft,
          onPrimaryContainer: const Color(0xFF5C1A05),
          secondary: BaytiColors.ink,
          onSecondary: Colors.white,
          onSurface: BaytiColors.ink,
          onSurfaceVariant: BaytiColors.muted,
          surfaceContainerLowest: BaytiColors.surface,
          surfaceContainerLow: BaytiColors.surfaceSoft,
          surfaceContainer: BaytiColors.surfaceSoft,
          surfaceContainerHigh: BaytiColors.surfaceSoft,
          surfaceContainerHighest: BaytiColors.surfaceSoft,
          outline: const Color(0xFF8A8A84),
          outlineVariant: BaytiColors.line,
        );
    final base = ThemeData(colorScheme: scheme, fontFamily: fontFamily);
    final text = base.textTheme.apply(
      bodyColor: BaytiColors.ink,
      displayColor: BaytiColors.ink,
    );
    const rounded14 = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(14)),
    );
    TextStyle label(double size, FontWeight weight, Color color) => TextStyle(
      fontFamily: fontFamily,
      fontSize: size,
      fontWeight: weight,
      color: color,
    );

    return base.copyWith(
      scaffoldBackgroundColor: BaytiColors.surface,
      textTheme: text.copyWith(
        headlineMedium: text.headlineMedium?.copyWith(
          fontWeight: FontWeight.w800,
        ),
        headlineSmall: text.headlineSmall?.copyWith(
          fontWeight: FontWeight.w800,
        ),
        titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        labelLarge: text.labelLarge?.copyWith(fontWeight: FontWeight.w700),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: BaytiColors.surface,
        foregroundColor: BaytiColors.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: label(22, FontWeight.w800, BaytiColors.ink),
      ),
      cardTheme: const CardThemeData(
        color: BaytiColors.surfaceSoft,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(18)),
        ),
      ),
      inputDecorationTheme: const InputDecorationTheme(
        filled: true,
        fillColor: BaytiColors.surfaceSoft,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(14)),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(14)),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(14)),
          borderSide: BorderSide(color: BaytiColors.orange, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: BaytiColors.orange,
          foregroundColor: Colors.white,
          minimumSize: const Size(48, 48),
          shape: rounded14,
          textStyle: label(15, FontWeight.w700, Colors.white),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: BaytiColors.ink,
          minimumSize: const Size(48, 48),
          shape: rounded14,
          side: const BorderSide(color: BaytiColors.line, width: 1.5),
          textStyle: label(15, FontWeight.w700, BaytiColors.ink),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: BaytiColors.orange,
          textStyle: label(14, FontWeight.w700, BaytiColors.orange),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: BaytiColors.ink,
        foregroundColor: Colors.white,
        elevation: 2,
        shape: StadiumBorder(),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: BaytiColors.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: BaytiColors.orangeSoft,
        elevation: 0,
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? label(12, FontWeight.w800, BaytiColors.orange)
              : label(12, FontWeight.w400, BaytiColors.muted),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? BaytiColors.orange
                : BaytiColors.muted,
          ),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        minVerticalPadding: 12,
        iconColor: BaytiColors.ink,
      ),
      dividerTheme: const DividerThemeData(color: BaytiColors.line, space: 1),
      chipTheme: ChipThemeData(
        backgroundColor: BaytiColors.surfaceSoft,
        side: BorderSide.none,
        shape: const StadiumBorder(),
        labelStyle: label(13, FontWeight.w700, BaytiColors.ink),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: BaytiColors.ink,
        contentTextStyle: label(14, FontWeight.w400, Colors.white),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
        ),
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: BaytiColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(22)),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: BaytiColors.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: BaytiColors.orange,
        linearTrackColor: BaytiColors.orangeSoft,
      ),
    );
  }
}
