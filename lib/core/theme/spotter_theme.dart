import 'package:flutter/material.dart';

/// Official Spotter brand palette constants from Section 6 of the specification.
abstract final class SpotterPalette {
  // Core brand blues
  static const Color spotterBlue = Color(0xFF3D7BFF);
  static const Color deepBlue = Color(0xFF2459D6);
  static const Color sky = Color(0xFFDCE6FF);
  static const Color darkBlueContainer = Color(0xFF132752);

  // Dark & Light neutral surfaces and ink
  static const Color ink = Color(0xFF0B0D10);
  static const Color graphite = Color(0xFF14171C);
  static const Color slate = Color(0xFF1C2026);
  static const Color paper = Color(0xFFF7F8FA);
  static const Color white = Color(0xFFFFFFFF);

  // Borders & hairlines
  static const Color hairlineDark = Color(0xFF262B33);
  static const Color hairlineLight = Color(0xFFE3E6EB);

  // Text & icons
  static const Color mist = Color(0xFFF2F4F7);
  static const Color fogDark = Color(0xFF8B93A1);
  static const Color fogLight = Color(0xFF5B6472);

  // Semantic: Detected sign (Amber)
  static const Color amberDark = Color(0xFFF5B94A);
  static const Color amberContainerDark = Color(0xFF3A2A0B);
  static const Color amberLight = Color(0xFF8A5A00);
  static const Color amberContainerLight = Color(0xFFFFEFD1);

  // Semantic: Broken rule (Coral)
  static const Color coralDark = Color(0xFFF0876B);
  static const Color coralContainerDark = Color(0xFF3D1D14);
  static const Color coralLight = Color(0xFFB4442A);
  static const Color coralContainerLight = Color(0xFFFFE4DC);

  // Destructive actions only
  static const Color redError = Color(0xFFFF5A5F);
}

/// Custom semantic colors for Spotter observations (detected signs, broken rules,
/// and kept/focus rules). Used as small chips or quiet accents, never full-screen fills.
@immutable
class SpotterSemanticColors extends ThemeExtension<SpotterSemanticColors> {
  const SpotterSemanticColors({
    required this.signForeground,
    required this.signContainer,
    required this.brokenForeground,
    required this.brokenContainer,
    required this.keptForeground,
    required this.keptContainer,
  });

  /// Foreground text/icon color for a detected behavioral sign (Amber).
  final Color signForeground;

  /// Background chip/card accent color for a detected behavioral sign.
  final Color signContainer;

  /// Foreground text/icon color for a broken rule (Coral).
  final Color brokenForeground;

  /// Background chip/card accent color for a broken rule.
  final Color brokenContainer;

  /// Foreground text/icon color for a kept rule or focus badge (Blue).
  final Color keptForeground;

  /// Background chip/card accent color for a kept rule or focus badge.
  final Color keptContainer;

  static const SpotterSemanticColors dark = SpotterSemanticColors(
    signForeground: SpotterPalette.amberDark,
    signContainer: SpotterPalette.amberContainerDark,
    brokenForeground: SpotterPalette.coralDark,
    brokenContainer: SpotterPalette.coralContainerDark,
    keptForeground: SpotterPalette.spotterBlue,
    keptContainer: SpotterPalette.darkBlueContainer,
  );

  static const SpotterSemanticColors light = SpotterSemanticColors(
    signForeground: SpotterPalette.amberLight,
    signContainer: SpotterPalette.amberContainerLight,
    brokenForeground: SpotterPalette.coralLight,
    brokenContainer: SpotterPalette.coralContainerLight,
    keptForeground: SpotterPalette.deepBlue,
    keptContainer: SpotterPalette.sky,
  );

  @override
  SpotterSemanticColors copyWith({
    Color? signForeground,
    Color? signContainer,
    Color? brokenForeground,
    Color? brokenContainer,
    Color? keptForeground,
    Color? keptContainer,
  }) {
    return SpotterSemanticColors(
      signForeground: signForeground ?? this.signForeground,
      signContainer: signContainer ?? this.signContainer,
      brokenForeground: brokenForeground ?? this.brokenForeground,
      brokenContainer: brokenContainer ?? this.brokenContainer,
      keptForeground: keptForeground ?? this.keptForeground,
      keptContainer: keptContainer ?? this.keptContainer,
    );
  }

  @override
  SpotterSemanticColors lerp(
    covariant ThemeExtension<SpotterSemanticColors>? other,
    double t,
  ) {
    if (other is! SpotterSemanticColors) {
      return this;
    }
    return SpotterSemanticColors(
      signForeground: Color.lerp(signForeground, other.signForeground, t)!,
      signContainer: Color.lerp(signContainer, other.signContainer, t)!,
      brokenForeground:
          Color.lerp(brokenForeground, other.brokenForeground, t)!,
      brokenContainer: Color.lerp(brokenContainer, other.brokenContainer, t)!,
      keptForeground: Color.lerp(keptForeground, other.keptForeground, t)!,
      keptContainer: Color.lerp(keptContainer, other.keptContainer, t)!,
    );
  }
}

/// Dedicated arm's-length typography tokens for Session Mode and tabular figures.
@immutable
class SpotterSessionTypography extends ThemeExtension<SpotterSessionTypography> {
  const SpotterSessionTypography({
    required this.focusRuleTitle,
    required this.activeRuleTitle,
    required this.ruleReason,
    required this.timerText,
    required this.observationQuote,
  });

  /// Primary focus rule in Session Mode — readable at 1 metre.
  final TextStyle focusRuleTitle;

  /// Active rules in Session Mode — large, calm, high-legibility.
  final TextStyle activeRuleTitle;

  /// Optional one-line "because..." reason below a rule.
  final TextStyle ruleReason;

  /// Quiet tabular-numeral session timer.
  final TextStyle timerText;

  /// Verbatim quote inside an observation card.
  final TextStyle observationQuote;

  factory SpotterSessionTypography.forColorScheme(ColorScheme scheme) {
    return SpotterSessionTypography(
      focusRuleTitle: TextStyle(
        fontSize: 26,
        height: 1.26,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.4,
        color: scheme.onSurface,
      ),
      activeRuleTitle: TextStyle(
        fontSize: 21,
        height: 1.32,
        fontWeight: FontWeight.w500,
        letterSpacing: -0.25,
        color: scheme.onSurface,
      ),
      ruleReason: TextStyle(
        fontSize: 15,
        height: 1.4,
        fontWeight: FontWeight.w400,
        color: scheme.onSurfaceVariant,
      ),
      timerText: TextStyle(
        fontSize: 14,
        height: 1.2,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.3,
        color: scheme.onSurfaceVariant,
        fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
      ),
      observationQuote: TextStyle(
        fontSize: 14,
        height: 1.38,
        fontWeight: FontWeight.w400,
        fontStyle: FontStyle.italic,
        color: scheme.onSurface,
      ),
    );
  }

  @override
  SpotterSessionTypography copyWith({
    TextStyle? focusRuleTitle,
    TextStyle? activeRuleTitle,
    TextStyle? ruleReason,
    TextStyle? timerText,
    TextStyle? observationQuote,
  }) {
    return SpotterSessionTypography(
      focusRuleTitle: focusRuleTitle ?? this.focusRuleTitle,
      activeRuleTitle: activeRuleTitle ?? this.activeRuleTitle,
      ruleReason: ruleReason ?? this.ruleReason,
      timerText: timerText ?? this.timerText,
      observationQuote: observationQuote ?? this.observationQuote,
    );
  }

  @override
  SpotterSessionTypography lerp(
    covariant ThemeExtension<SpotterSessionTypography>? other,
    double t,
  ) {
    if (other is! SpotterSessionTypography) {
      return this;
    }
    return SpotterSessionTypography(
      focusRuleTitle:
          TextStyle.lerp(focusRuleTitle, other.focusRuleTitle, t)!,
      activeRuleTitle:
          TextStyle.lerp(activeRuleTitle, other.activeRuleTitle, t)!,
      ruleReason: TextStyle.lerp(ruleReason, other.ruleReason, t)!,
      timerText: TextStyle.lerp(timerText, other.timerText, t)!,
      observationQuote:
          TextStyle.lerp(observationQuote, other.observationQuote, t)!,
    );
  }
}

/// Builds the Material 3 Dark and Light themes for Spotter.
/// Dynamic wallpaper colors are intentionally never used so brand semantics stay exact.
abstract final class SpotterTheme {
  static ColorScheme get darkColorScheme {
    final ColorScheme seeded = ColorScheme.fromSeed(
      seedColor: SpotterPalette.spotterBlue,
      brightness: Brightness.dark,
    );
    return seeded.copyWith(
      primary: SpotterPalette.spotterBlue,
      onPrimary: SpotterPalette.ink,
      primaryContainer: SpotterPalette.darkBlueContainer,
      onPrimaryContainer: SpotterPalette.sky,
      surface: SpotterPalette.ink,
      onSurface: SpotterPalette.mist,
      surfaceContainerLowest: const Color(0xFF07090B),
      surfaceContainerLow: const Color(0xFF101317),
      surfaceContainer: SpotterPalette.graphite,
      surfaceContainerHigh: SpotterPalette.slate,
      surfaceContainerHighest: const Color(0xFF232830),
      onSurfaceVariant: SpotterPalette.fogDark,
      outlineVariant: SpotterPalette.hairlineDark,
      outline: const Color(0xFF434B57),
      tertiary: SpotterPalette.amberDark,
      onTertiary: SpotterPalette.ink,
      tertiaryContainer: SpotterPalette.amberContainerDark,
      onTertiaryContainer: SpotterPalette.amberDark,
      error: SpotterPalette.redError,
      onError: SpotterPalette.ink,
    );
  }

  static ColorScheme get lightColorScheme {
    final ColorScheme seeded = ColorScheme.fromSeed(
      seedColor: SpotterPalette.spotterBlue,
      brightness: Brightness.light,
    );
    return seeded.copyWith(
      primary: SpotterPalette.deepBlue,
      onPrimary: SpotterPalette.white,
      primaryContainer: SpotterPalette.sky,
      onPrimaryContainer: SpotterPalette.ink,
      surface: SpotterPalette.paper,
      onSurface: SpotterPalette.ink,
      surfaceContainerLowest: SpotterPalette.white,
      surfaceContainerLow: SpotterPalette.white,
      surfaceContainer: SpotterPalette.white,
      surfaceContainerHigh: SpotterPalette.white,
      surfaceContainerHighest: const Color(0xFFEEF1F6),
      onSurfaceVariant: SpotterPalette.fogLight,
      outlineVariant: SpotterPalette.hairlineLight,
      outline: const Color(0xFFB8C0CC),
      tertiary: SpotterPalette.amberLight,
      onTertiary: SpotterPalette.white,
      tertiaryContainer: SpotterPalette.amberContainerLight,
      onTertiaryContainer: SpotterPalette.amberLight,
      error: SpotterPalette.redError,
      onError: SpotterPalette.white,
    );
  }

  static ThemeData get dark => _buildTheme(
        colorScheme: darkColorScheme,
        semanticColors: SpotterSemanticColors.dark,
      );

  static ThemeData get light => _buildTheme(
        colorScheme: lightColorScheme,
        semanticColors: SpotterSemanticColors.light,
      );

  static ThemeData _buildTheme({
    required ColorScheme colorScheme,
    required SpotterSemanticColors semanticColors,
  }) {
    final TextTheme textTheme = _buildTextTheme(colorScheme);
    final SpotterSessionTypography sessionTypography =
        SpotterSessionTypography.forColorScheme(colorScheme);

    return ThemeData(
      useMaterial3: true,
      brightness: colorScheme.brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: colorScheme.surface,
      textTheme: textTheme,
      dividerTheme: DividerThemeData(
        color: colorScheme.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: colorScheme.surface,
        foregroundColor: colorScheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: colorScheme.surfaceContainer,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: colorScheme.outlineVariant, width: 1),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 52),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          textStyle: textTheme.labelLarge,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          side: BorderSide(color: colorScheme.outlineVariant),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: colorScheme.surfaceContainerHigh,
        side: BorderSide(color: colorScheme.outlineVariant),
        labelStyle: textTheme.labelMedium,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
      ),
      extensions: <ThemeExtension<dynamic>>[
        semanticColors,
        sessionTypography,
      ],
    );
  }

  static TextTheme _buildTextTheme(ColorScheme scheme) {
    final Color onSurface = scheme.onSurface;
    final Color onSurfaceVariant = scheme.onSurfaceVariant;

    return TextTheme(
      displayLarge: TextStyle(
        fontSize: 40,
        height: 1.15,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.8,
        color: onSurface,
      ),
      displayMedium: TextStyle(
        fontSize: 34,
        height: 1.18,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.6,
        color: onSurface,
      ),
      displaySmall: TextStyle(
        fontSize: 28,
        height: 1.22,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.4,
        color: onSurface,
      ),
      headlineLarge: TextStyle(
        fontSize: 24,
        height: 1.26,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.3,
        color: onSurface,
      ),
      headlineMedium: TextStyle(
        fontSize: 20,
        height: 1.3,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        color: onSurface,
      ),
      headlineSmall: TextStyle(
        fontSize: 18,
        height: 1.33,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.15,
        color: onSurface,
      ),
      titleLarge: TextStyle(
        fontSize: 18,
        height: 1.35,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
        color: onSurface,
      ),
      titleMedium: TextStyle(
        fontSize: 16,
        height: 1.4,
        fontWeight: FontWeight.w600,
        letterSpacing: 0,
        color: onSurface,
      ),
      titleSmall: TextStyle(
        fontSize: 14,
        height: 1.4,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.1,
        color: onSurface,
      ),
      bodyLarge: TextStyle(
        fontSize: 16,
        height: 1.48,
        fontWeight: FontWeight.w400,
        color: onSurface,
      ),
      bodyMedium: TextStyle(
        fontSize: 14,
        height: 1.45,
        fontWeight: FontWeight.w400,
        color: onSurface,
      ),
      bodySmall: TextStyle(
        fontSize: 13,
        height: 1.4,
        fontWeight: FontWeight.w400,
        color: onSurfaceVariant,
      ),
      labelLarge: TextStyle(
        fontSize: 15,
        height: 1.25,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.1,
        color: onSurface,
      ),
      labelMedium: TextStyle(
        fontSize: 13,
        height: 1.25,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.15,
        color: onSurface,
      ),
      labelSmall: TextStyle(
        fontSize: 11,
        height: 1.2,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.4,
        color: onSurfaceVariant,
        fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
      ),
    );
  }
}

extension SpotterThemeContext on BuildContext {
  SpotterSemanticColors get spotterColors =>
      Theme.of(this).extension<SpotterSemanticColors>()!;

  SpotterSessionTypography get sessionTypography =>
      Theme.of(this).extension<SpotterSessionTypography>()!;
}
