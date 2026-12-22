import 'package:material_ui/material_ui.dart' as material;
import 'package:flutter_test/flutter_test.dart';
import 'package:plebeian/i18n/strings.g.dart';
import 'package:plebeian/providers/theme_provider.dart';
import 'package:plebeian/screens/settings/settings_utils.dart';
import 'package:plebeian/services/settings_service.dart';
import 'package:plebeian/theme/design_theme.dart';
import 'package:plebeian/theme/mono_tokens.dart';

import '../test_helpers/prefs.dart';

void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
    LocaleSettings.setLocaleSync(AppLocale.en);
  });

  test('defaults to Auto and updates on design-language changes', () async {
    final provider = ThemeProvider();
    addTearDown(provider.dispose);
    await Future.delayed(Duration.zero);
    expect(provider.designLanguage, DesignLanguage.auto);
    var notified = 0;
    provider.addListener(() => notified++);
    await SettingsService.instance.write(SettingsService.designLanguage, DesignLanguage.fluent);
    expect(provider.designLanguage, DesignLanguage.fluent);
    expect(provider.theme.extension<MonoTokens>()!.designLanguage, DesignLanguage.fluent);
    expect(notified, 1);
  });

  test('Trendy Round Corners is on by default and reaches the theme when switched off', () async {
    final provider = ThemeProvider();
    addTearDown(provider.dispose);
    await Future.delayed(Duration.zero);
    bool rounded(material.ThemeData theme) => theme.extension<MonoTokens>()!.roundCorners;
    expect(rounded(provider.theme), isTrue);

    var notified = 0;
    provider.addListener(() => notified++);
    await SettingsService.instance.write(SettingsService.trendyRoundCorners, false);
    expect(rounded(provider.theme), isFalse);
    expect(notified, 1);

    final restarted = ThemeProvider();
    addTearDown(restarted.dispose);
    expect(rounded(restarted.theme), isFalse, reason: 'the saved choice applies from the first frame');
  });

  test('the saved language is available immediately on startup', () async {
    await SettingsService.instance.write(SettingsService.designLanguage, DesignLanguage.cupertino);
    final provider = ThemeProvider();
    addTearDown(provider.dispose);
    expect(provider.designLanguage, DesignLanguage.cupertino);
    expect(
      identical(provider.theme, designTheme(material.Brightness.dark, designLanguage: DesignLanguage.cupertino)),
      isTrue,
    );
  });

  test('former theme preferences are absent from the editable and exportable settings', () {
    for (final prefs in [SettingsService.editableAppPrefs, SettingsService.portablePrefs]) {
      expect(prefs.map((pref) => pref.key), isNot(contains('theme_mode')));
      expect(prefs.map((pref) => pref.key), isNot(contains('custom_theme_palette')));
      expect(prefs, contains(SettingsService.designLanguage));
    }
  });

  testWidgets('regex dialog localizes its field label and validation error', (tester) async {
    // A deferred locale library loads on the real event loop, not fake async.
    await tester.runAsync(() => LocaleSettings.setLocale(AppLocale.de));
    addTearDown(() => LocaleSettings.setLocaleSync(AppLocale.en));

    await tester.pumpWidget(
      material.MaterialApp(
        home: material.Scaffold(
          body: material.Builder(
            builder: (context) => material.TextButton(
              onPressed: () => showRegexInputDialog(
                context: context,
                title: 'Muster',
                currentValue: '^intro',
                defaultValue: '',
                onSave: (_) async {},
              ),
              child: const material.Text('Öffnen'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Öffnen'));
    await tester.pumpAndSettle();
    expect(find.text('Regulärer Ausdruck'), findsOneWidget);
    await tester.enterText(find.byType(material.TextField), '[');
    await tester.pump();
    expect(find.text('Ungültiger regulärer Ausdruck'), findsOneWidget);
  });
}
