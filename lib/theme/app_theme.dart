import 'package:flutter/material.dart';

/// Colours with a fixed meaning that Material roles do not cover.
@immutable
class GreenhouseColors extends ThemeExtension<GreenhouseColors> {
  const GreenhouseColors({
    required this.temperature,
    required this.humidity,
    required this.watering,
    required this.warning,
    required this.warningContainer,
    required this.onWarningContainer,
  });

  /// Chart and marker colours, one per measurement, never swapped.
  final Color temperature;
  final Color humidity;
  final Color watering;

  final Color warning;
  final Color warningContainer;
  final Color onWarningContainer;

  static GreenhouseColors of(BuildContext context) =>
      Theme.of(context).extension<GreenhouseColors>()!;

  static const light = GreenhouseColors(
    temperature: Color(0xFFC2512B),
    humidity: Color(0xFF2F6BD8),
    watering: Color(0xFF1F8A4C),
    warning: Color(0xFFA65A00),
    warningContainer: Color(0xFFFFE6C4),
    onWarningContainer: Color(0xFF4A2800),
  );

  static const dark = GreenhouseColors(
    temperature: Color(0xFFDE6E45),
    humidity: Color(0xFF5588EE),
    watering: Color(0xFF3BA867),
    warning: Color(0xFFF0B25E),
    warningContainer: Color(0xFF4A3110),
    onWarningContainer: Color(0xFFFFDDAE),
  );

  @override
  GreenhouseColors copyWith() => this;

  @override
  GreenhouseColors lerp(GreenhouseColors? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return GreenhouseColors(
      temperature: mix(temperature, other.temperature),
      humidity: mix(humidity, other.humidity),
      watering: mix(watering, other.watering),
      warning: mix(warning, other.warning),
      warningContainer: mix(warningContainer, other.warningContainer),
      onWarningContainer: mix(onWarningContainer, other.onWarningContainer),
    );
  }
}

abstract final class AppTheme {
  static final light = _build(_lightScheme, GreenhouseColors.light);
  static final dark = _build(_darkScheme, GreenhouseColors.dark);

  static const _lightScheme = ColorScheme(
    brightness: Brightness.light,
    primary: Color(0xFF1F6B45),
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFFCDE8D4),
    onPrimaryContainer: Color(0xFF0B3A22),
    secondary: Color(0xFF4B6354),
    onSecondary: Color(0xFFFFFFFF),
    secondaryContainer: Color(0xFFD8E7DA),
    onSecondaryContainer: Color(0xFF1C3526),
    error: Color(0xFFB3261E),
    onError: Color(0xFFFFFFFF),
    errorContainer: Color(0xFFF9DEDC),
    onErrorContainer: Color(0xFF410E0B),
    surface: Color(0xFFF1F5F0),
    onSurface: Color(0xFF14241B),
    onSurfaceVariant: Color(0xFF4C5D52),
    surfaceContainerLowest: Color(0xFFFFFFFF),
    surfaceContainerLow: Color(0xFFF9FBF8),
    surfaceContainer: Color(0xFFE8EFE7),
    surfaceContainerHigh: Color(0xFFE0E9DF),
    surfaceContainerHighest: Color(0xFFD6E1D6),
    outline: Color(0xFF75867A),
    outlineVariant: Color(0xFFCAD6CB),
    inverseSurface: Color(0xFF22332A),
    onInverseSurface: Color(0xFFEDF3EC),
    inversePrimary: Color(0xFF8AD3A4),
  );

  static const _darkScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: Color(0xFF86D0A0),
    onPrimary: Color(0xFF06301B),
    primaryContainer: Color(0xFF1F5136),
    onPrimaryContainer: Color(0xFFC9EBD4),
    secondary: Color(0xFFB2CCB9),
    onSecondary: Color(0xFF1E3527),
    secondaryContainer: Color(0xFF2C4435),
    onSecondaryContainer: Color(0xFFD0E6D6),
    error: Color(0xFFF2B8B5),
    onError: Color(0xFF601410),
    errorContainer: Color(0xFF6B231E),
    onErrorContainer: Color(0xFFF9DEDC),
    surface: Color(0xFF0E1814),
    onSurface: Color(0xFFE4EDE5),
    onSurfaceVariant: Color(0xFFA9B9AD),
    surfaceContainerLowest: Color(0xFF15231D),
    surfaceContainerLow: Color(0xFF14211B),
    surfaceContainer: Color(0xFF1A2A22),
    surfaceContainerHigh: Color(0xFF21332A),
    surfaceContainerHighest: Color(0xFF2B4035),
    outline: Color(0xFF7D8F83),
    outlineVariant: Color(0xFF2F4338),
    inverseSurface: Color(0xFFE0E9E0),
    onInverseSurface: Color(0xFF1B2A22),
    inversePrimary: Color(0xFF1F6B45),
  );

  static ThemeData _build(ColorScheme scheme, GreenhouseColors colors) {
    final base = ThemeData(
      colorScheme: scheme,
      fontFamily: 'Figtree',
      scaffoldBackgroundColor: scheme.surface,
      extensions: [colors],
    );
    final text = base.textTheme;
    TextStyle style(
      TextStyle? from,
      double size,
      FontWeight weight, {
      double height = 1.3,
      double spacing = 0,
    }) => from!.copyWith(
      fontSize: size,
      fontWeight: weight,
      height: height,
      letterSpacing: spacing,
    );
    return base.copyWith(
      textTheme: text.copyWith(
        displayMedium: style(
          text.displayMedium,
          48,
          FontWeight.w600,
          height: 1.05,
          spacing: -1.2,
        ),
        headlineMedium: style(
          text.headlineMedium,
          28,
          FontWeight.w700,
          height: 1.15,
          spacing: -0.5,
        ),
        titleLarge: style(text.titleLarge, 20, FontWeight.w700, spacing: -0.2),
        titleMedium: style(text.titleMedium, 16, FontWeight.w600),
        bodyLarge: style(text.bodyLarge, 16, FontWeight.w400, height: 1.45),
        bodyMedium: style(text.bodyMedium, 14, FontWeight.w400, height: 1.45),
        bodySmall: style(text.bodySmall, 13, FontWeight.w400, height: 1.4),
        labelLarge: style(text.labelLarge, 15, FontWeight.w600),
        labelMedium: style(text.labelMedium, 13, FontWeight.w600),
        labelSmall: style(text.labelSmall, 12, FontWeight.w500),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 20,
        titleTextStyle: TextStyle(
          fontFamily: 'Figtree',
          fontSize: 22,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
          color: scheme.onSurface,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.primaryContainer,
        height: 72,
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: scheme.surfaceContainerLowest,
        indicatorColor: scheme.primaryContainer,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: const Size(64, 48)),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 48),
          side: BorderSide(color: scheme.outline),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerLowest,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.outline),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: scheme.primary,
        inactiveTrackColor: scheme.surfaceContainerHighest,
        thumbColor: scheme.primary,
        activeTickMarkColor: Colors.transparent,
        inactiveTickMarkColor: Colors.transparent,
        showValueIndicator: ShowValueIndicator.onDrag,
      ),
    );
  }
}
