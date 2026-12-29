import 'package:create_flutter_app/config.dart';

/// Builds the generated `lib/constants/theme.dart` source file for [config].
///
/// Supports three theming configurations:
/// - `flex_color_scheme` only
/// - `flex_color_scheme` + `google_fonts` (passes `GoogleFonts.inter().fontFamily`)
/// - `google_fonts` only (Material 3 `ThemeData` with `GoogleFonts.interTextTheme`)
String buildThemeDart(Config config) {
  if (config.useFlexColorScheme && config.useGoogleFonts) {
    return _flexWithGoogleFontsTheme;
  }
  if (config.useFlexColorScheme) {
    return _flexOnlyTheme;
  }
  return _googleFontsOnlyTheme;
}

const String _flexOnlyTheme = '''
import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// The [AppTheme] defines light and dark themes for the app.
///
/// Theme setup for FlexColorScheme package v8 (`^8.2.0`).
///
/// Use it in a [MaterialApp] like this:
///
/// ```dart
/// MaterialApp(
///   theme: AppTheme.light,
///   darkTheme: AppTheme.dark,
/// );
/// ```
abstract final class AppTheme {
  /// Light mode theme.
  static final ThemeData light = FlexThemeData.light(
    scheme: FlexScheme.greys,
    subThemesData: const FlexSubThemesData(
      interactionEffects: true,
      tintedDisabledControls: true,
      useM2StyleDividerInM3: true,
      inputDecoratorIsFilled: true,
      inputDecoratorBorderType: FlexInputBorderType.outline,
      alignedDropdown: true,
      navigationRailUseIndicator: true,
    ),
    visualDensity: FlexColorScheme.comfortablePlatformDensity,
    cupertinoOverrideTheme: const CupertinoThemeData(applyThemeToAll: true),
  );

  /// Dark mode theme.
  static final ThemeData dark = FlexThemeData.dark(
    scheme: FlexScheme.greys,
    subThemesData: const FlexSubThemesData(
      interactionEffects: true,
      tintedDisabledControls: true,
      blendOnColors: true,
      useM2StyleDividerInM3: true,
      inputDecoratorIsFilled: true,
      inputDecoratorBorderType: FlexInputBorderType.outline,
      alignedDropdown: true,
      navigationRailUseIndicator: true,
    ),
    visualDensity: FlexColorScheme.comfortablePlatformDensity,
    cupertinoOverrideTheme: const CupertinoThemeData(applyThemeToAll: true),
  );
}
''';

const String _flexWithGoogleFontsTheme = '''
import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// The [AppTheme] defines light and dark themes for the app.
///
/// Theme setup for FlexColorScheme package v8 (`^8.2.0`) with Google Fonts
/// (`^8.0.0`).
///
/// Use it in a [MaterialApp] like this:
///
/// ```dart
/// MaterialApp(
///   theme: AppTheme.light,
///   darkTheme: AppTheme.dark,
/// );
/// ```
abstract final class AppTheme {
  /// Light mode theme.
  static final ThemeData light = FlexThemeData.light(
    scheme: FlexScheme.greys,
    subThemesData: const FlexSubThemesData(
      interactionEffects: true,
      tintedDisabledControls: true,
      useM2StyleDividerInM3: true,
      inputDecoratorIsFilled: true,
      inputDecoratorBorderType: FlexInputBorderType.outline,
      alignedDropdown: true,
      navigationRailUseIndicator: true,
    ),
    visualDensity: FlexColorScheme.comfortablePlatformDensity,
    cupertinoOverrideTheme: const CupertinoThemeData(applyThemeToAll: true),
    fontFamily: GoogleFonts.inter().fontFamily,
  );

  /// Dark mode theme.
  static final ThemeData dark = FlexThemeData.dark(
    scheme: FlexScheme.greys,
    subThemesData: const FlexSubThemesData(
      interactionEffects: true,
      tintedDisabledControls: true,
      blendOnColors: true,
      useM2StyleDividerInM3: true,
      inputDecoratorIsFilled: true,
      inputDecoratorBorderType: FlexInputBorderType.outline,
      alignedDropdown: true,
      navigationRailUseIndicator: true,
    ),
    visualDensity: FlexColorScheme.comfortablePlatformDensity,
    cupertinoOverrideTheme: const CupertinoThemeData(applyThemeToAll: true),
    fontFamily: GoogleFonts.inter().fontFamily,
  );
}
''';

const String _googleFontsOnlyTheme = '''
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// The [AppTheme] defines light and dark themes for the app.
///
/// Theme setup using Material 3 with Google Fonts (`^8.0.0`).
///
/// Use it in a [MaterialApp] like this:
///
/// ```dart
/// MaterialApp(
///   theme: AppTheme.light,
///   darkTheme: AppTheme.dark,
/// );
/// ```
abstract final class AppTheme {
  /// Light mode theme.
  static final ThemeData light = _buildTheme(Brightness.light);

  /// Dark mode theme.
  static final ThemeData dark = _buildTheme(Brightness.dark);

  static ThemeData _buildTheme(Brightness brightness) {
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: Colors.indigo,
        brightness: brightness,
      ),
    );
    return base.copyWith(
      textTheme: GoogleFonts.interTextTheme(base.textTheme),
    );
  }
}
''';
