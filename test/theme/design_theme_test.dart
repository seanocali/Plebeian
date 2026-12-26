import 'package:cupertino_ui/cupertino_ui.dart' as cupertino;
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plebeian/theme/design_language.dart';
import 'package:plebeian/theme/design_theme.dart';
import 'package:plebeian/theme/mono_tokens.dart';

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('Auto resolves each platform', () {
    final languages = {
      TargetPlatform.android: DesignLanguage.material,
      TargetPlatform.iOS: DesignLanguage.cupertino,
      TargetPlatform.macOS: DesignLanguage.cupertino,
      TargetPlatform.windows: DesignLanguage.fluent,
      TargetPlatform.linux: DesignLanguage.material,
      TargetPlatform.fuchsia: DesignLanguage.material,
    };
    for (final entry in languages.entries) {
      debugDefaultTargetPlatformOverride = entry.key;
      final automatic = designTheme(Brightness.light, designLanguage: DesignLanguage.auto);
      expect(automatic.platform, entry.key);
      expect(automatic.extension<MonoTokens>()!.designLanguage, entry.value);
      for (final language in DesignLanguage.values.where((value) => value != DesignLanguage.auto)) {
        expect(language.resolve(entry.key), language);
      }
    }
  });

  for (final language in [DesignLanguage.material, DesignLanguage.cupertino, DesignLanguage.fluent]) {
    for (final brightness in Brightness.values) {
      test('$language $brightness uses native accent colors and shared rendering tokens', () {
        final theme = designTheme(brightness, designLanguage: language);
        final expected = switch (language) {
          DesignLanguage.cupertino =>
            brightness == Brightness.dark
                ? cupertino.CupertinoColors.systemBlue.darkColor
                : cupertino.CupertinoColors.systemBlue.color,
          DesignLanguage.fluent => fluent.FluentThemeData(
            brightness: brightness,
          ).accentColor.defaultBrushFor(brightness),
          _ => ThemeData(useMaterial3: true, brightness: brightness).colorScheme.primary,
        };
        expect(theme.colorScheme.primary, expected);
        expect(theme.extension<MonoTokens>()!.accent, expected);
        expect(theme.brightness, brightness);
        expect(theme.platform, defaultTargetPlatform);
        expect(theme.extension<MonoTokens>()!.bg, theme.scaffoldBackgroundColor);
        expect(theme.filledButtonTheme.style!.backgroundColor!.resolve(const {}), expected);
        expect(theme.filledButtonTheme.style!.backgroundColor!.resolve(const {WidgetState.disabled}), isNot(expected));
        expect(identical(theme, designTheme(brightness, designLanguage: language)), isTrue);
      });
    }
  }

  test('brightness, language and platform participate in the cache key', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final material = designTheme(Brightness.light);
    expect(identical(material, designTheme(Brightness.dark)), isFalse);
    expect(identical(material, designTheme(Brightness.light, designLanguage: DesignLanguage.fluent)), isFalse);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(identical(material, designTheme(Brightness.light)), isFalse);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(identical(material, designTheme(Brightness.light)), isTrue);
  });

  test('only Linux falls back to the bundled CJK fonts', () {
    const bundled = ['Go Noto Current', 'Go Noto Current Hangul'];
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    final linux = designTheme(Brightness.dark).textTheme;
    expect(linux.bodyMedium!.fontFamilyFallback, bundled);
    expect(linux.titleMedium!.fontFamilyFallback, bundled);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(designTheme(Brightness.dark).textTheme.bodyMedium!.fontFamilyFallback, isNull);
  });
}
