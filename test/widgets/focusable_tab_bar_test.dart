import 'dart:ui' show SemanticsAction, Tristate;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plebeian/widgets/focusable_tab_bar.dart';

import '../test_helpers/theme.dart';

Widget _app(Widget child) => MaterialApp(
  theme: ThemeData(extensions: const [testMonoTokens]),
  home: Scaffold(body: child),
);

void main() {
  late List<FocusNode> nodes;
  setUp(() => nodes = List.generate(3, (i) => FocusNode(debugLabel: 'tab_$i')));
  tearDown(() {
    for (final node in nodes) {
      node.dispose();
    }
  });

  testWidgets('tapping a tab selects it and moves the indicator', (tester) async {
    var selected = 0;
    await tester.pumpWidget(
      _app(
        StatefulBuilder(
          builder: (context, setState) => FocusableTabBar(
            selectedIndex: selected,
            tabs: [
              for (var i = 0; i < 3; i++)
                FocusableTabItem(label: 'T$i', focusNode: nodes[i], onSelect: () => setState(() => selected = i)),
            ],
          ),
        ),
      ),
    );

    await tester.tap(find.text('T2'));
    await tester.pumpAndSettle();

    expect(selected, 2);
    expect(tester.widget<TabBar>(find.byType(TabBar)).controller!.index, 2);
  });

  testWidgets('a selection made elsewhere, or a changed tab count, moves the indicator', (tester) async {
    Widget bar(int count, int selected) => _app(
      FocusableTabBar(
        selectedIndex: selected,
        tabs: [for (var i = 0; i < count; i++) FocusableTabItem(label: 'T$i', focusNode: nodes[i], onSelect: () {})],
      ),
    );
    int shown() => tester.widget<TabBar>(find.byType(TabBar)).controller!.index;

    await tester.pumpWidget(bar(3, 0));
    await tester.pumpWidget(bar(3, 2));
    await tester.pumpAndSettle();
    expect(shown(), 2);

    await tester.pumpWidget(bar(2, 1));
    await tester.pumpAndSettle();
    expect(shown(), 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('remote keys reach the focused tab, and focus on its ink response moves to it', (tester) async {
    final log = <String>[];
    await tester.pumpWidget(
      _app(
        FocusableTabBar(
          tabs: [
            for (var i = 0; i < 3; i++)
              FocusableTabItem(
                label: 'T$i',
                focusNode: nodes[i],
                onSelect: () => log.add('select $i'),
                onNavigateRight: i < 2 ? nodes[i + 1].requestFocus : null,
                onNavigateDown: () => log.add('down $i'),
              ),
          ],
        ),
      ),
    );

    nodes[0].requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(nodes[1].hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    expect(log, ['select 1', 'down 1']);

    nodes[2].enclosingScope!.requestFocus();
    nodes[2].parent!.requestFocus();
    await tester.pumpAndSettle();
    expect(nodes[2].hasPrimaryFocus, isTrue);
  });

  testWidgets('the Tab key stops once per tab in both directions', (tester) async {
    final before = FocusNode(debugLabel: 'before');
    final after = FocusNode(debugLabel: 'after');
    addTearDown(before.dispose);
    addTearDown(after.dispose);
    await tester.pumpWidget(
      _app(
        Column(
          children: [
            TextButton(focusNode: before, onPressed: () {}, child: const Text('before')),
            FocusableTabBar(
              tabs: [for (var i = 0; i < 3; i++) FocusableTabItem(label: 'T$i', focusNode: nodes[i], onSelect: () {})],
            ),
            TextButton(focusNode: after, onPressed: () {}, child: const Text('after')),
          ],
        ),
      ),
    );
    before.requestFocus();
    await tester.pumpAndSettle();

    final stops = [before, ...nodes, after];
    for (final node in stops.skip(1)) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, node);
    }
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    for (final node in stops.reversed.skip(1)) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, node);
    }
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  });

  testWidgets('long press and right click open the context menu; a tap still selects', (tester) async {
    final log = <String>[];
    await tester.pumpWidget(
      _app(
        FocusableTabBar(
          tabs: [
            FocusableTabItem(
              label: 'T0',
              focusNode: nodes[0],
              onSelect: () => log.add('select'),
              onContextMenu: (position) => log.add(position == null ? 'menu key' : 'menu pointer'),
            ),
          ],
        ),
      ),
    );

    await tester.tap(find.text('T0'));
    await tester.longPress(find.text('T0'));
    await tester.tap(find.text('T0'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(log, ['select', 'menu pointer', 'menu pointer']);
  });

  testWidgets('losing focus cancels a pending long press', (tester) async {
    var menus = 0;
    await tester.pumpWidget(
      _app(
        FocusableTabBar(
          tabs: [
            FocusableTabItem(label: 'T0', focusNode: nodes[0], onSelect: () {}, onContextMenu: (_) => menus++),
            FocusableTabItem(label: 'T1', focusNode: nodes[1], onSelect: () {}),
          ],
        ),
      ),
    );
    nodes[0].requestFocus();
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
    nodes[1].requestFocus();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);

    expect(menus, 0);
  });

  testWidgets('a tab exposes one operable node with its selected state', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(
        FocusableTabBar(
          tabs: [for (var i = 0; i < 2; i++) FocusableTabItem(label: 'T$i', focusNode: nodes[i], onSelect: () {})],
        ),
      ),
    );

    final node = tester.getSemantics(find.text('T0')).getSemanticsData();
    expect(node.label, contains('T0'));
    expect(node.flagsCollection.isSelected, Tristate.isTrue);
    expect(node.hasAction(SemanticsAction.tap), isTrue);
    semantics.dispose();
  });

  testWidgets('poster tabs fit their image and label', (tester) async {
    await tester.pumpWidget(
      _app(
        FocusableTabBar(
          tabs: [
            FocusableTabItem(
              label: 'Season 1',
              focusNode: nodes[0],
              onSelect: () {},
              topImage: const SizedBox(width: 72, height: 108),
            ),
          ],
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(TabBar)).height, greaterThan(108 + 16));
  });
}
