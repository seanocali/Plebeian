import 'package:cupertino_ui/cupertino_ui.dart' as cupertino;
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plebeian/theme/design_theme.dart';
import 'package:plebeian/theme/design_language.dart';
import 'package:plebeian/widgets/focusable_list_tile.dart';
import 'package:plebeian/widgets/setting_tile.dart';
import 'package:plebeian/widgets/settings_section.dart';

/// Settings rows must render exactly like every other row in the app on every
/// platform. Each row type is measured against an untouched [FocusableListTile]
/// — the app-wide reference row — rather than against a hard-coded size, so the
/// assertions still hold if the app's row density is ever retuned.
void main() {
  for (final platform in [TargetPlatform.android, TargetPlatform.macOS]) {
    testWidgets('settings rows match the standard app row on $platform', (tester) async {
      await tester.pumpWidget(_harness(platform));

      final referenceTitle = _titleFontSize(tester, 'Clear Cache');
      final referenceSubtitle = _subtitleFontSize(tester, 'Clear cached data');
      final referenceHeight = tester.getSize(find.byKey(const ValueKey('reference'))).height;

      // The dense ListTile title/subtitle sizes; spelled out so a silent
      // theme-wide inflation can't make every side of the comparison agree.
      expect(referenceTitle, 13);
      expect(referenceSubtitle, 12);

      for (final title in ['View Logs', 'Enable Thing', 'View Mode', 'Account']) {
        expect(_titleFontSize(tester, title), referenceTitle, reason: '$title title size');
      }
      for (final subtitle in ['View application logs', 'Toggles the thing', 'signed in']) {
        expect(_subtitleFontSize(tester, subtitle), referenceSubtitle, reason: '$subtitle subtitle size');
      }
      for (final key in ['navigation', 'switch', 'plain']) {
        expect(tester.getSize(find.byKey(ValueKey(key))).height, referenceHeight, reason: '$key row height');
      }
    });
  }

  for (final language in [DesignLanguage.cupertino, DesignLanguage.fluent]) {
    testWidgets('$language switch rows can be operated by pointer and keyboard', (tester) async {
      final focusNode = FocusNode();
      addTearDown(focusNode.dispose);
      var value = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: designTheme(Brightness.dark, designLanguage: language),
          home: Scaffold(
            body: SettingsGroup(
              children: [
                StatefulBuilder(
                  builder: (context, setState) => FocusableSwitchListTile(
                    focusNode: focusNode,
                    title: const Text('Enable setting'),
                    value: value,
                    onChanged: (next) => setState(() => value = next),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      final control = language == DesignLanguage.cupertino
          ? find.byType(cupertino.CupertinoSwitch)
          : find.byType(fluent.ToggleSwitch);
      expect(control, findsOneWidget);

      await tester.tap(control);
      await tester.pumpAndSettle();
      expect(value, isTrue);

      await tester.tap(find.text('Enable setting'));
      await tester.pumpAndSettle();
      expect(value, isFalse);

      focusNode.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(value, isTrue);
    });
  }

  for (final language in [DesignLanguage.material, DesignLanguage.cupertino, DesignLanguage.fluent]) {
    testWidgets('$language uses a standard segmented button with pointer and keyboard selection', (tester) async {
      var selected = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: designTheme(Brightness.dark, designLanguage: language),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 320,
                child: StatefulBuilder(
                  builder: (context, setState) => SegmentedSetting<int>(
                    icon: Icons.view_list,
                    title: 'View mode',
                    segments: const [
                      ButtonSegment(value: 0, label: Text('First')),
                      ButtonSegment(value: 1, label: Text('Second')),
                      ButtonSegment(value: 2, label: Text('Third')),
                    ],
                    selected: selected,
                    onChanged: (next) => setState(() => selected = next),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final control = find.byType(SegmentedButton<int>);
      expect(control, findsOneWidget);
      expect(tester.widget<SegmentedButton<int>>(control).selected, {0});

      await tester.tap(find.text('Second'));
      await tester.pumpAndSettle();
      expect(selected, 1);

      Focus.of(tester.element(find.text('Second'))).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(Focus.of(tester.element(find.text('Third'))).hasPrimaryFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(selected, 2);
      expect(tester.widget<SegmentedButton<int>>(control).selected, {2});
    });
  }
}

double? _titleFontSize(WidgetTester tester, String text) {
  final finder = find.text(text);
  final inherited = DefaultTextStyle.of(tester.element(finder)).style;
  return inherited.merge(tester.widget<Text>(finder).style).fontSize;
}

double? _subtitleFontSize(WidgetTester tester, String text) =>
    DefaultTextStyle.of(tester.element(find.text(text))).style.fontSize;

Widget _harness(TargetPlatform platform) {
  return MaterialApp(
    theme: designTheme(Brightness.light).copyWith(platform: platform),
    home: Scaffold(
      body: SettingsGroup(
        children: [
          SettingNavigationTile(
            key: const ValueKey('navigation'),
            icon: Icons.article,
            title: 'View Logs',
            subtitle: 'View application logs',
            onTap: () {},
          ),
          FocusableListTile(
            key: const ValueKey('reference'),
            leading: const Icon(Icons.cleaning_services),
            title: const Text('Clear Cache'),
            subtitle: const Text('Clear cached data'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {},
          ),
          FocusableSwitchListTile(
            key: const ValueKey('switch'),
            secondary: const Icon(Icons.toggle_on),
            title: const Text('Enable Thing'),
            subtitle: const Text('Toggles the thing'),
            value: true,
            onChanged: (_) {},
          ),
          SegmentedSetting<String>(
            icon: Icons.view_list,
            title: 'View Mode',
            segments: const [
              ButtonSegment(value: 'grid', label: Text('Grid')),
              ButtonSegment(value: 'list', label: Text('List')),
            ],
            selected: 'grid',
            onChanged: (_) {},
          ),
          // Non-interactive info rows are plain ListTiles; the group hands them
          // the same geometry as their interactive siblings.
          const ListTile(key: ValueKey('plain'), title: Text('Account'), subtitle: Text('signed in')),
        ],
      ),
    ),
  );
}
