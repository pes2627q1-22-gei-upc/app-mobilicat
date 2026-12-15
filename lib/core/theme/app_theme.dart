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

  // ── Mode fosc ─────────────────────────────────────────────────────────
  /// Fons de les pantalles en mode fosc.
  static const Color darkBackground = Color(0xFF121212);

  /// Targetes, fulls i barres en mode fosc.
  static const Color darkSurface = Color(0xFF1E1E1E);

  /// Fons de llistes i targetes secundàries en mode fosc.
  static const Color darkSurfaceVariant = Color(0xFF2A2A2E);

  /// Vores en mode fosc.
  static const Color darkBorder = Color(0x3DFFFFFF);

  /// Text principal en mode fosc.
  static const Color darkTextPrimary = Color(0xFFF1F2F6);

  /// Text secundari en mode fosc.
  static const Color darkTextSecondary = Color(0xFFB7BDCB);

  /// Text apagat en mode fosc.
  static const Color darkTextMuted = Color(0xFF8E95A5);

  /// Blau clar per a icones i accents sobre fons fosc (el blau marí no es
  /// veuria).
  static const Color darkAccent = Color(0xFFC9D1E8);

  /// Barra inferior en mode fosc: el blau del logotip (#607AEB) una mica
  /// més fosc, perquè el text blanc s'hi llegeixi bé (contrast 5,8:1).
  static const Color navBarBlue = Color(0xFF3F5AD3);

  // ── Colors segons el mode (clar o fosc) ──────────────────────────────
  // Els widgets fan servir aquests en lloc dels colors fixos de dalt perquè
  // el mode fosc es vegi bé. En mode clar donen exactament els mateixos.

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  /// Fons de targetes i fulls (blanc en mode clar).
  static Color surfaceOf(BuildContext context) =>
      isDark(context) ? darkSurface : surface;

  /// Fons gris clar de llistes i targetes secundàries.
  static Color backgroundOf(BuildContext context) =>
      isDark(context) ? darkSurfaceVariant : backgroundLight;

  /// Fons de les pantalles.
  static Color screenOf(BuildContext context) =>
      isDark(context) ? darkBackground : surface;

  static Color borderOf(BuildContext context) =>
      isDark(context) ? darkBorder : borderLight;

  static Color textPrimaryOf(BuildContext context) =>
      isDark(context) ? darkTextPrimary : textPrimary;

  static Color textSecondaryOf(BuildContext context) =>
      isDark(context) ? darkTextSecondary : textSecondary;

  static Color textMutedOf(BuildContext context) =>
      isDark(context) ? darkTextMuted : textMuted;

  /// Fons de la barra inferior: taronja en mode clar, blau en mode fosc.
  static Color navBarOf(BuildContext context) =>
      isDark(context) ? navBarBlue : navBarAmber;

  /// Text i icones de la barra inferior.
  static Color navBarContentOf(BuildContext context) =>
      isDark(context) ? Colors.white : navBarContent;

  /// Quadre de la pestanya activa i la icona que hi va a dins.
  static Color navBarIndicatorOf(BuildContext context) =>
      isDark(context) ? Colors.white : primaryDark;

  static Color navBarSelectedIconOf(BuildContext context) =>
      isDark(context) ? navBarBlue : Colors.white;

  /// Blau marí de títols i icones; en mode fosc, un blau clar.
  static Color primaryOf(BuildContext context) =>
      isDark(context) ? darkAccent : primaryDark;

  /// [light] en mode clar i [dark] en mode fosc.
  static Color pick(BuildContext context, Color light, Color dark) =>
      isDark(context) ? dark : light;

  /// [color] llegible com a text o icona: igual en mode clar; en mode fosc
  /// s'aclareix només el que cal per arribar a [minContrast] sobre [on] (per
  /// defecte, el fons de les targetes).
  static Color readableOf(
    BuildContext context,
    Color color, {
    Color on = darkSurface,
    double minContrast = 5,
  }) {
    if (!isDark(context)) return color;
    final background = on.computeLuminance();
    for (var step = 0; step <= 20; step++) {
      final candidate = Color.lerp(color, Colors.white, step / 20)!;
      final luminance = candidate.computeLuminance();
      final ratio = (luminance + 0.05) / (background + 0.05);
      if (ratio >= minContrast) return candidate;
    }
    return Colors.white;
  }

  /// Gris dels textos d'ajuda (`Colors.grey[600]` en mode clar).
  static Color greyTextOf(BuildContext context) =>
      pick(context, Colors.grey.shade600, darkTextSecondary);

  /// Gris de les línies separadores (`Colors.grey.shade300` en mode clar).
  static Color greyDividerOf(BuildContext context) =>
      pick(context, Colors.grey.shade300, darkBorder);

  // Colors d'estat per a text i icones sobre fons fosc (4,5:1 com a mínim
  // sobre `darkSurface`); en mode clar es manté el color de cada lloc.
  static const Color darkError = Color(0xFFFF8A80);
  static const Color darkSuccess = Color(0xFF6FCF97);
  static const Color darkInfo = Color(0xFF74B9FF);
  static const Color darkWarning = Color(0xFFF5C27A);

  /// Vermell d'error (text i icones): [light] en mode clar.
  static Color errorOf(
    BuildContext context, [
    Color light = const Color(0xFFD32F2F),
  ]) => pick(context, light, darkError);

  /// Verd d'èxit (text i icones): [light] en mode clar.
  static Color successOf(
    BuildContext context, [
    Color light = const Color(0xFF1B7F45),
  ]) => pick(context, light, darkSuccess);

  /// Blau informatiu (text i icones): [light] en mode clar.
  static Color infoOf(
    BuildContext context, [
    Color light = const Color(0xFF1C7ED6),
  ]) => pick(context, light, darkInfo);

  /// Taronja d'avís (text i icones): [light] en mode clar.
  static Color warningOf(
    BuildContext context, [
    Color light = const Color(0xFF8A4B00),
  ]) => pick(context, light, darkWarning);

  /// [light] tal qual en mode clar (p. ex. un blau marí concret) i el blau
  /// clar d'accent en mode fosc, perquè es llegeixi sobre fons fosc.
  static Color navyOf(BuildContext context, Color light) =>
      isDark(context) ? darkAccent : light;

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

  /// Tema fosc: els mateixos colors de marca sobre fons fosc.
  static ThemeData get dark => ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: ColorScheme.fromSeed(
      seedColor: primaryDark,
      brightness: Brightness.dark,
      primary: darkAccent,
      onPrimary: primaryDark,
      secondary: navBarAmber,
      surface: darkSurface,
      onSurface: darkTextPrimary,
    ),
    scaffoldBackgroundColor: darkBackground,
    fontFamily: 'Roboto',
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      foregroundColor: darkTextPrimary,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
    ),
    dividerColor: darkBorder,
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: darkSurface,
      surfaceTintColor: Colors.transparent,
    ),
    dialogTheme: const DialogThemeData(backgroundColor: darkSurface),
    cardTheme: const CardThemeData(color: darkSurfaceVariant),
  );
}
