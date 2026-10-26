import 'package:flutter/material.dart';

/// Centralized visual theme definition for MobiliCat.
abstract final class AppTheme {
  // ── Primary colors inspired by the design ──────────────────────────────
  /// Deep navy blue for icons, add button, and primary accents.
  static const Color primaryDark = Color(0xFF243054);

  /// Medium navy blue for secondary states.
  static const Color primaryMedium = Color(0xFF384A78);

  /// Warm amber / golden yellow for the bottom navigation bar.
  static const Color navBarAmber = Color(0xFFEEA83B);

  /// Text and icon color for the bottom navigation bar.
  static const Color navBarContent = Color(0xFF1E284A);

  /// Accent orange for the Mobilicat logo.
  static const Color accentOrange = Color(0xFFF09A24);

  /// Pure white surface.
  static const Color surface = Colors.white;

  /// Light grey background for lists and placeholders.
  static const Color backgroundLight = Color(0xFFF8F9FA);

  /// Subtle border for white cards and chips.
  static const Color borderLight = Color(0xFFE2E4EB);

  /// Primary dark text.
  static const Color textPrimary = Color(0xFF161824);

  /// Muted secondary text.
  static const Color textSecondary = Color(0xFF6C6C80);

  /// Muted placeholder text ("On vols anar?").
  static const Color textMuted = Color(0xFF8B95A5);

  /// Standard soft shadow for floating cards.
  static List<BoxShadow> get softShadow => [
    BoxShadow(
      color: Colors.black.withAlpha(20),
      blurRadius: 16,
      offset: const Offset(0, 4),
    ),
  ];

  // ── ThemeData ─────────────────────────────────────────────────────────
  static ThemeData get light => ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: primaryDark,
      primary: primaryDark,
      secondary: navBarAmber,
      surface: surface,
    ),
    scaffoldBackgroundColor: surface,
    fontFamily: 'Roboto',
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
    ),
  );
}
