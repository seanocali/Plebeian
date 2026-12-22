import 'package:cupertino_ui/cupertino_ui.dart' as cupertino;
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'design_language.dart';
import 'gapped_track_shape.dart';
import 'mono_tokens.dart';

final Map<({Brightness brightness, TargetPlatform platform, DesignLanguage language, bool roundCorners}), ThemeData>
_themes = {};

/// Rendering colours come from the selected design system. The app's shared
/// widgets consume those colours through Material's scheme and layout tokens.
ThemeData designTheme(
  Brightness brightness, {
  DesignLanguage designLanguage = DesignLanguage.material,
  bool roundCorners = true,
}) {
  final platform = defaultTargetPlatform;
  final language = designLanguage.resolve(platform);
  return _themes.putIfAbsent((
    brightness: brightness,
    platform: platform,
    language: language,
    roundCorners: roundCorners,
  ), () => _buildTheme(brightness, platform, language, roundCorners));
}

typedef _DesignColors = ({ColorScheme scheme, Color background, Color card});

_DesignColors _designColors(Brightness brightness, TargetPlatform platform, DesignLanguage language) {
  switch (language) {
    case DesignLanguage.cupertino:
      Color native(cupertino.CupertinoDynamicColor color) =>
          brightness == Brightness.dark ? color.darkColor : color.color;
      final background = native(cupertino.CupertinoColors.systemGroupedBackground);
      final card = native(cupertino.CupertinoColors.secondarySystemGroupedBackground);
      final primary = native(cupertino.CupertinoColors.systemBlue);
      final text = native(cupertino.CupertinoColors.label);
      final muted = Color.alphaBlend(native(cupertino.CupertinoColors.secondaryLabel), card);
      final separator = native(cupertino.CupertinoColors.separator);
      final scheme = ColorScheme.fromSeed(seedColor: primary, brightness: brightness).copyWith(
        primary: primary,
        onPrimary: _foregroundOn(primary),
        surface: card,
        surfaceContainerLowest: background,
        surfaceContainerLow: card,
        surfaceContainer: card,
        surfaceContainerHigh: native(cupertino.CupertinoColors.tertiarySystemGroupedBackground),
        surfaceContainerHighest: native(cupertino.CupertinoColors.tertiarySystemGroupedBackground),
        onSurface: text,
        onSurfaceVariant: muted,
        outline: separator,
        outlineVariant: separator,
        error: native(cupertino.CupertinoColors.systemRed),
      );
      return (scheme: scheme, background: background, card: card);
    case DesignLanguage.fluent:
      final native = fluent.FluentThemeData(brightness: brightness);
      final resources = native.resources;
      final background = resources.solidBackgroundFillColorBase;
      final card = Color.alphaBlend(resources.cardBackgroundFillColorDefault, background);
      final primary = native.accentColor.defaultBrushFor(brightness);
      final scheme = ColorScheme.fromSeed(seedColor: primary, brightness: brightness).copyWith(
        primary: primary,
        onPrimary: _foregroundOn(primary),
        surface: card,
        surfaceContainerLowest: background,
        surfaceContainerLow: card,
        surfaceContainer: card,
        surfaceContainerHigh: card,
        surfaceContainerHighest: card,
        onSurface: Color.alphaBlend(resources.textFillColorPrimary, card),
        onSurfaceVariant: Color.alphaBlend(resources.textFillColorSecondary, card),
        outline: resources.cardStrokeColorDefaultSolid,
        outlineVariant: resources.cardStrokeColorDefault,
        error: resources.systemFillColorCritical,
      );
      return (scheme: scheme, background: background, card: card);
    case DesignLanguage.material:
    case DesignLanguage.auto:
      final scheme = ThemeData(useMaterial3: true, brightness: brightness, platform: platform).colorScheme;
      return (scheme: scheme, background: scheme.surface, card: scheme.surfaceContainerLow);
  }
}

Color _foregroundOn(Color background) =>
    ThemeData.estimateBrightnessForColor(background) == Brightness.dark ? Colors.white : Colors.black;

ThemeData _buildTheme(Brightness brightness, TargetPlatform platform, DesignLanguage language, bool roundCorners) {
  final colors = _designColors(brightness, platform, language);
  final scheme = colors.scheme;
  final (smallRadius, mediumRadius, largeRadius, innerRadius, groupGap) = switch (language) {
    DesignLanguage.cupertino => (8.0, 12.0, 14.0, 0.0, 1.0),
    DesignLanguage.fluent => (4.0, 6.0, 8.0, 4.0, 4.0),
    _ => (8.0, 12.0, 20.0, 5.0, 2.0),
  };
  final clickableCursor = WidgetStateProperty.resolveWith<MouseCursor>(
    (states) => states.contains(WidgetState.disabled) ? MouseCursor.defer : SystemMouseCursors.click,
  );
  final buttonStyle = ButtonStyle(
    mouseCursor: clickableCursor,
    padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 18, vertical: 14)),
    elevation: const WidgetStatePropertyAll(0),
    backgroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.disabled) ? scheme.onSurface.withValues(alpha: 0.12) : scheme.primary,
    ),
    foregroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.disabled) ? scheme.onSurface.withValues(alpha: 0.38) : scheme.onPrimary,
    ),
    shape: WidgetStatePropertyAll(
      language == DesignLanguage.material
          ? const StadiumBorder()
          : RoundedRectangleBorder(borderRadius: BorderRadius.circular(mediumRadius)),
    ),
  );

  final base = ThemeData(
    platform: platform,
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamilyFallback: platform == TargetPlatform.linux ? const ['Go Noto Current', 'Go Noto Current Hangul'] : null,
    splashFactory: language == DesignLanguage.material ? InkRipple.splashFactory : NoSplash.splashFactory,
    focusColor: scheme.onSurface.withValues(alpha: 0.12),
    hoverColor: scheme.onSurface.withValues(alpha: 0.05),
    dividerColor: scheme.outlineVariant,
    scaffoldBackgroundColor: colors.background,
    appBarTheme: AppBarTheme(
      backgroundColor: colors.background,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      foregroundColor: scheme.onSurface,
    ),
    cardTheme: CardThemeData(
      color: colors.card,
      elevation: 0,
      margin: .zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(language == DesignLanguage.fluent ? 8 : 14)),
    ),
    inputDecorationTheme: _inputDecorationTheme(scheme, mediumRadius),
    elevatedButtonTheme: ElevatedButtonThemeData(style: buttonStyle),
    filledButtonTheme: FilledButtonThemeData(style: buttonStyle),
    textButtonTheme: TextButtonThemeData(style: ButtonStyle(mouseCursor: clickableCursor)),
    outlinedButtonTheme: OutlinedButtonThemeData(style: ButtonStyle(mouseCursor: clickableCursor)),
    iconButtonTheme: IconButtonThemeData(style: ButtonStyle(mouseCursor: clickableCursor)),
    // The shared player controls use the gapped track and handle geometry.
    sliderTheme: SliderThemeData(
      inactiveTrackColor: scheme.onSurface.withValues(alpha: 0.12),
      trackHeight: 16,
      trackGap: 6,
      thumbSize: const WidgetStatePropertyAll(Size(4, 20)),
      thumbShape: const HandleThumbShape(),
      trackShape: const GappedTrackShape(),
      tickMarkShape: const RoundSliderTickMarkShape(tickMarkRadius: 2),
      // ignore: deprecated_member_use
      year2023: false,
    ),
    dividerTheme: DividerThemeData(space: 0, thickness: 1, color: scheme.outlineVariant),
    listTileTheme: ListTileThemeData(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      iconColor: scheme.onSurface,
      textColor: scheme.onSurface,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: colors.background,
      elevation: 0,
      indicatorColor: language == DesignLanguage.material ? scheme.secondaryContainer : Colors.transparent,
      labelTextStyle: WidgetStatePropertyAll(TextStyle(color: scheme.onSurfaceVariant, fontSize: 11)),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final active = states.contains(WidgetState.selected);
        return IconThemeData(opacity: active ? 1 : 0.6, size: 22, color: active ? scheme.primary : scheme.onSurface);
      }),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: scheme.inverseSurface,
      contentTextStyle: TextStyle(color: scheme.onInverseSurface),
      actionTextColor: scheme.inversePrimary,
      elevation: 6,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
      insetPadding: const EdgeInsets.all(16),
    ),
  );

  return base.copyWith(
    textTheme: base.textTheme.copyWith(bodySmall: base.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
    extensions: [
      MonoTokens(
        designLanguage: language,
        roundCorners: roundCorners,
        radiusSm: smallRadius,
        radiusMd: mediumRadius,
        radiusLg: largeRadius,
        radiusXs: innerRadius,
        groupGap: groupGap,
        space: 12,
        fast: const Duration(milliseconds: 120),
        normal: const Duration(milliseconds: 200),
        slow: const Duration(milliseconds: 300),
        expressive: const Duration(milliseconds: 350),
        bg: colors.background,
        surface: colors.card,
        outline: scheme.outlineVariant,
        text: scheme.onSurface,
        textMuted: scheme.onSurfaceVariant,
        accent: scheme.primary,
      ),
    ],
  );
}

InputDecorationTheme _inputDecorationTheme(ColorScheme scheme, double radius) {
  final border = OutlineInputBorder(borderRadius: BorderRadius.circular(radius), borderSide: BorderSide.none);
  return InputDecorationTheme(
    filled: true,
    fillColor: WidgetStateColor.resolveWith(
      (states) => scheme.onSurface.withValues(alpha: states.contains(WidgetState.focused) ? 0.18 : 0.08),
    ),
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    border: border,
    enabledBorder: border,
    focusedBorder: border,
    hintStyle: TextStyle(color: scheme.onSurfaceVariant),
  );
}
