import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plebeian/theme/design_language.dart';
import 'package:plebeian/theme/design_theme.dart';
import 'package:plebeian/theme/stock_material_theme.dart';
import 'package:plebeian/utils/dialogs.dart';
import 'package:plebeian/widgets/focusable_list_tile.dart';
import 'package:plebeian/widgets/settings_page.dart';
import 'package:plebeian/widgets/settings_section.dart';

Widget _app(DesignLanguage language, {VoidCallback? onTap}) => MaterialApp(
  key: const ValueKey('app'),
  theme: designTheme(Brightness.dark, designLanguage: language),
  home: SettingsPage(
    title: const Text('Page'),
    children: [
      SettingsGroup(
        title: 'Section',
        children: [
          FocusableListTile(
            leading: const Icon(Icons.info),
            title: const Text('Row'),
            subtitle: const Text('Description'),
            onTap: onTap ?? () {},
          ),
          FocusableSwitchListTile(title: const Text('Switch'), value: true, onChanged: (_) {}),
          SegmentedSetting<int>(
            icon: Icons.view_list,
            title: 'Choice',
            segments: const [
              ButtonSegment(value: 0, label: Text('A')),
              ButtonSegment(value: 1, label: Text('B')),
            ],
            selected: 0,
            onChanged: (_) {},
          ),
        ],
      ),
      const SizedBox(height: 2000),
    ],
  ),
);

/// The same rows in a plain Flutter app, as the yardstick.
Widget _plainApp() => MaterialApp(
  key: const ValueKey('plain'),
  theme: ThemeData(brightness: Brightness.dark),
  home: Scaffold(
    body: ListView(
      children: [
        ListTile(
          leading: const Icon(Icons.info),
          title: const Text('Row'),
          subtitle: const Text('Description'),
          onTap: () {},
        ),
        SwitchListTile(title: const Text('Switch'), value: true, onChanged: (_) {}),
      ],
    ),
  ),
);

TextStyle _style(WidgetTester tester, String text) {
  final finder = find.text(text);
  return DefaultTextStyle.of(tester.element(finder)).style.merge(tester.widget<Text>(finder).style);
}

void main() {
  testWidgets('Material settings rows match a plain Flutter app', (tester) async {
    Map<String, Object?> measure() => {
      'row': tester.getSize(find.widgetWithText(ListTile, 'Row')),
      'switch': tester.getSize(find.widgetWithText(ListTile, 'Switch')),
      'title': _style(tester, 'Row').fontSize,
      'titleColor': _style(tester, 'Row').color,
      'description': _style(tester, 'Description').fontSize,
      'descriptionColor': _style(tester, 'Description').color,
      'titleLeft': tester.getTopLeft(find.text('Row')).dx,
      'iconColor': IconTheme.of(tester.element(find.byIcon(Icons.info))).color,
    };

    await tester.pumpWidget(_plainApp());
    final plain = measure();
    expect(plain['title'], 16);
    expect(plain['description'], 14);

    await tester.pumpWidget(_app(DesignLanguage.material));
    await tester.pumpAndSettle();
    expect(measure(), plain);
    expect(_style(tester, 'Choice').fontSize, 16);
    final scheme = Theme.of(tester.element(find.text('Row'))).colorScheme;
    expect(_style(tester, 'Section').color, scheme.primary);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Material app bar tints once content scrolls under it', (tester) async {
    await tester.pumpWidget(_app(DesignLanguage.material));
    await tester.pumpAndSettle();
    Color? barColor() =>
        tester.widget<Material>(find.descendant(of: find.byType(AppBar), matching: find.byType(Material)).first).color;
    final atRest = barColor();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(barColor(), isNot(atRest));
  });

  testWidgets('rows stay reachable and activatable by keyboard', (tester) async {
    var taps = 0;
    await tester.pumpWidget(_app(DesignLanguage.material, onTap: () => taps++));
    await tester.pumpAndSettle();
    Focus.of(tester.element(find.text('Row'))).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(taps, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(Focus.of(tester.element(find.text('Switch'))).hasPrimaryFocus, isTrue);
  });

  testWidgets('dialogs opened from a row keep the stock rows', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: designTheme(Brightness.dark),
        home: StockMaterialTheme(
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () => showScopedDialog<void>(
                context: context,
                builder: (_) => AlertDialog(
                  content: FocusableListTile(title: const Text('Option'), onTap: () {}),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(_style(tester, 'Option').fontSize, 16);
  });

  for (final language in [DesignLanguage.cupertino, DesignLanguage.fluent]) {
    testWidgets('$language settings keep their own theme', (tester) async {
      await tester.pumpWidget(_app(language));
      await tester.pumpAndSettle();
      final context = tester.element(find.text('Row'));
      expect(usesStockMaterial(context), isFalse);
      expect(Theme.of(context).listTileTheme, designTheme(Brightness.dark, designLanguage: language).listTileTheme);
    });
  }
}
