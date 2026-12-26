import 'package:cupertino_ui/cupertino_ui.dart' as cupertino;
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plebeian/i18n/strings.g.dart';
import 'package:plebeian/providers/theme_provider.dart';
import 'package:plebeian/screens/settings/appearance_settings_screen.dart';
import 'package:plebeian/services/settings_service.dart';
import 'package:plebeian/theme/design_theme.dart';
import 'package:plebeian/theme/mono_tokens.dart';
import 'package:provider/provider.dart';

import '../../test_helpers/prefs.dart';

void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
    LocaleSettings.setLocaleSync(AppLocale.en);
  });

  testWidgets('appearance screen renders every reorganized group', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1000, 3000);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final theme = ThemeProvider();
    addTearDown(theme.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<ThemeProvider>.value(
        value: theme,
        child: MaterialApp(theme: designTheme(Brightness.dark), home: const AppearanceSettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    for (final group in [
      t.settings.display,
      t.settings.libraryAndCards,
      t.settings.homeScreen,
      t.settings.navigation,
    ]) {
      expect(find.text(group), findsOneWidget, reason: 'group $group missing');
    }
    expect(find.byWidgetPredicate((widget) => widget is SegmentedButton), findsNWidgets(6));
    expect(find.text(t.settings.moviePosterMode), findsOneWidget);
    expect(SettingsService.instance.read(SettingsService.movieThumbnails), isFalse);
    await tester.tap(find.text(t.settings.episodeThumbnail).first);
    await tester.pumpAndSettle();
    expect(SettingsService.instance.read(SettingsService.movieThumbnails), isTrue);
    expect(SettingsService.instance.read(SettingsService.episodePosterMode), EpisodePosterMode.seriesPoster);
    expect(find.text(t.settings.episodePosterMode), findsOneWidget);
    await tester.ensureVisible(find.text(t.settings.episodeThumbnail).last);
    await tester.tap(find.text(t.settings.episodeThumbnail).last);
    await tester.pumpAndSettle();
    expect(SettingsService.instance.read(SettingsService.episodePosterMode), EpisodePosterMode.episodeThumbnail);
    await tester.tap(find.text(t.settings.seriesPoster));
    await tester.pumpAndSettle();
    expect(SettingsService.instance.read(SettingsService.episodePosterMode), EpisodePosterMode.seriesPoster);
    expect(SettingsService.instance.read(SettingsService.movieThumbnails), isTrue);
    await tester.tap(find.text(t.settings.moviePoster));
    await tester.pumpAndSettle();
    expect(SettingsService.instance.read(SettingsService.movieThumbnails), isFalse);
    final scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text(t.settings.liveTv), 500, scrollable: scrollable);
    expect(find.text(t.settings.liveTvDefaultFavorites), findsOneWidget);
    // Moved away: profile prompt and performance overlay no longer live here.
    expect(find.text(t.settings.requireProfileSelectionOnOpen), findsNothing);
    expect(find.text(t.settings.autoHidePerformanceOverlay), findsNothing);
  });

  testWidgets('Design Language replaces the single-option theme selector', (tester) async {
    final theme = ThemeProvider();
    addTearDown(theme.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<ThemeProvider>.value(
        value: theme,
        child: MaterialApp(theme: designTheme(Brightness.dark), home: const AppearanceSettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Theme'), findsNothing);
    expect(find.text(t.settings.designLanguage), findsOneWidget);
    expect(SettingsService.instance.read(SettingsService.appTheme), AppTheme.standard);
  });

  testWidgets('Design Language persists and switches the settings UI live', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1000, 3000);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final theme = ThemeProvider();
    addTearDown(theme.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<ThemeProvider>.value(
        value: theme,
        child: Consumer<ThemeProvider>(
          builder: (_, provider, _) => MaterialApp(theme: provider.theme, home: const AppearanceSettingsScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(SettingsService.instance.read(SettingsService.designLanguage), DesignLanguage.auto);

    for (final language in [
      DesignLanguage.cupertino,
      DesignLanguage.fluent,
      DesignLanguage.material,
      DesignLanguage.auto,
    ]) {
      await tester.tap(find.text(t.settings.designLanguage));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey(language)));
      await tester.pumpAndSettle();

      expect(SettingsService.instance.read(SettingsService.designLanguage), language);
      expect(theme.designLanguage, language);
      final screen = tester.element(find.byType(AppearanceSettingsScreen));
      final resolved = language.resolve(Theme.of(screen).platform);
      expect(tokens(screen).designLanguage, resolved);
      expect(
        find.byType(cupertino.CupertinoListSection),
        resolved == DesignLanguage.cupertino ? findsWidgets : findsNothing,
      );
      expect(
        find.byType(cupertino.CupertinoSwitch),
        resolved == DesignLanguage.cupertino ? findsWidgets : findsNothing,
      );
      if (resolved == DesignLanguage.cupertino) {
        final switches = tester.widgetList<cupertino.CupertinoSwitch>(find.byType(cupertino.CupertinoSwitch));
        expect(switches.every((control) => control.activeTrackColor == null && control.applyTheme == false), isTrue);
      }
      expect(find.byType(fluent.Card), resolved == DesignLanguage.fluent ? findsWidgets : findsNothing);
      expect(find.byType(fluent.ToggleSwitch), resolved == DesignLanguage.fluent ? findsWidgets : findsNothing);
    }
  });
}
