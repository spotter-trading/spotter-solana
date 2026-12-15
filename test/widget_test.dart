import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotter/core/theme/spotter_theme.dart';

double _contrastRatio(Color a, Color b) {
  final double lumA = a.computeLuminance();
  final double lumB = b.computeLuminance();
  final double brightest = math.max(lumA, lumB);
  final double darkest = math.min(lumA, lumB);
  return (brightest + 0.05) / (darkest + 0.05);
}

void main() {
  group('Official Spotter Palette & WCAG Contrast', () {
    test('Dark theme matches official brand hex tokens', () {
      final ThemeData dark = SpotterTheme.dark;
      final ColorScheme scheme = dark.colorScheme;
      final SpotterSemanticColors semantic =
          dark.extension<SpotterSemanticColors>()!;

      expect(scheme.primary, const Color(0xFF3D7BFF)); // Spotter blue
      expect(scheme.onPrimary, const Color(0xFF0B0D10)); // Ink
      expect(scheme.surface, const Color(0xFF0B0D10)); // Ink
      expect(scheme.surfaceContainer, const Color(0xFF14171C)); // Graphite
      expect(scheme.surfaceContainerHigh, const Color(0xFF1C2026)); // Slate
      expect(scheme.outlineVariant, const Color(0xFF262B33)); // Hairline
      expect(scheme.onSurfaceVariant, const Color(0xFF8B93A1)); // Fog
      expect(scheme.onSurface, const Color(0xFFF2F4F7)); // Mist
      expect(scheme.tertiary, const Color(0xFFF5B94A)); // Amber
      expect(scheme.tertiaryContainer, const Color(0xFF3A2A0B));
      expect(scheme.error, const Color(0xFFFF5A5F)); // Red

      expect(semantic.signForeground, const Color(0xFFF5B94A));
      expect(semantic.signContainer, const Color(0xFF3A2A0B));
      expect(semantic.brokenForeground, const Color(0xFFF0876B)); // Coral
      expect(semantic.brokenContainer, const Color(0xFF3D1D14));
    });

    test('Light theme matches official brand hex tokens', () {
      final ThemeData light = SpotterTheme.light;
      final ColorScheme scheme = light.colorScheme;
      final SpotterSemanticColors semantic =
          light.extension<SpotterSemanticColors>()!;

      expect(scheme.primary, const Color(0xFF2459D6)); // Deep blue
      expect(scheme.onPrimary, const Color(0xFFFFFFFF)); // White
      expect(scheme.primaryContainer, const Color(0xFFDCE6FF)); // Sky
      expect(scheme.surface, const Color(0xFFF7F8FA)); // Paper
      expect(scheme.onSurface, const Color(0xFF0B0D10)); // Ink
      expect(scheme.surfaceContainer, const Color(0xFFFFFFFF)); // White
      expect(scheme.outlineVariant, const Color(0xFFE3E6EB)); // Hairline light
      expect(scheme.onSurfaceVariant, const Color(0xFF5B6472)); // Fog light
      expect(scheme.error, const Color(0xFFFF5A5F)); // Red

      expect(semantic.signForeground, const Color(0xFF8A5A00));
      expect(semantic.signContainer, const Color(0xFFFFEFD1));
      expect(semantic.brokenForeground, const Color(0xFFB4442A));
      expect(semantic.brokenContainer, const Color(0xFFFFE4DC));
    });

    test('All text/icon and background pairings meet WCAG AA contrast (>= 4.5)',
        () {
      final ColorScheme dark = SpotterTheme.darkColorScheme;
      const SpotterSemanticColors darkSem = SpotterSemanticColors.dark;

      expect(_contrastRatio(dark.onSurface, dark.surface), greaterThan(4.5));
      expect(
        _contrastRatio(dark.onSurface, dark.surfaceContainer),
        greaterThan(4.5),
      );
      expect(
        _contrastRatio(dark.onSurfaceVariant, dark.surface),
        greaterThan(4.5),
      );
      expect(
        _contrastRatio(dark.onSurfaceVariant, dark.surfaceContainer),
        greaterThan(4.5),
      );
      expect(
        _contrastRatio(dark.onSurfaceVariant, dark.surfaceContainerHigh),
        greaterThan(4.5),
      );
      expect(_contrastRatio(dark.onPrimary, dark.primary), greaterThan(4.5));
      expect(
        _contrastRatio(darkSem.signForeground, darkSem.signContainer),
        greaterThan(4.5),
      );
      expect(
        _contrastRatio(darkSem.brokenForeground, darkSem.brokenContainer),
        greaterThan(4.5),
      );

      final ColorScheme light = SpotterTheme.lightColorScheme;
      const SpotterSemanticColors lightSem = SpotterSemanticColors.light;

      expect(_contrastRatio(light.onSurface, light.surface), greaterThan(4.5));
      expect(
        _contrastRatio(light.onSurface, light.surfaceContainer),
        greaterThan(4.5),
      );
      expect(
        _contrastRatio(light.onSurfaceVariant, dark.surface),
        isNotNull,
      );
      expect(
        _contrastRatio(light.onSurfaceVariant, light.surface),
        greaterThan(4.5),
      );
      expect(
        _contrastRatio(light.onSurfaceVariant, light.surfaceContainer),
        greaterThan(4.5),
      );
      expect(_contrastRatio(light.onPrimary, light.primary), greaterThan(4.5));
      expect(
        _contrastRatio(lightSem.signForeground, lightSem.signContainer),
        greaterThan(4.5),
      );
      expect(
        _contrastRatio(lightSem.brokenForeground, lightSem.brokenContainer),
        greaterThan(4.5),
      );
    });
  });
}
