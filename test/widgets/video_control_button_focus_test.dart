import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:plebeian/focus/input_mode_tracker.dart';
import 'package:plebeian/theme/media_colors.dart';
import 'package:plebeian/utils/platform_detector.dart';
import 'package:plebeian/widgets/video_controls/video_control_button.dart';
import 'package:plebeian/widgets/video_controls/widgets/player_focus_disc.dart';

import '../test_helpers/theme.dart';

/// A focused player control on top of video inverts (#2383): the icon turns
/// black on a solid disc instead of sitting on a faint translucent fill that
/// vanishes over a bright frame. The inversion is a D-pad/keyboard affordance
/// only, and it must not erase the dimming of an unavailable control.
void main() {
  late FocusNode node;

  setUp(() => node = FocusNode(debugLabel: 'control'));
  tearDown(() => node.dispose());

  Widget shell({Color? color, VoidCallback? onPressed, bool isActive = false, ThemeData? theme}) => InputModeTracker(
    child: MaterialApp(
      theme: theme ?? ThemeData(extensions: const [testMonoTokens]),
      home: Scaffold(
        body: Center(
          child: VideoControlButton(
            icon: Icons.pause,
            color: color,
            isActive: isActive,
            focusNode: node,
            onPressed: onPressed ?? () {},
            semanticLabel: 'Pause',
          ),
        ),
      ),
    ),
  );

  Color? iconColor(WidgetTester tester) => tester.widget<Icon>(find.byType(Icon)).color;

  Future<void> enterKeyboardMode(WidgetTester tester) async {
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
  }

  testWidgets('TV has a larger remote target and a gold focus disc', (tester) async {
    TvDetectionService.debugSetAppleTVOverride(true);
    addTearDown(() => TvDetectionService.debugSetAppleTVOverride(null));
    await tester.pumpWidget(shell());
    await enterKeyboardMode(tester);
    node.requestFocus();
    await tester.pumpAndSettle();
    final target = tester.getSize(find.byType(IconButton));
    expect(target.shortestSide, greaterThanOrEqualTo(52));
    final disc = tester.widget<AnimatedContainer>(
      find.descendant(of: find.byType(PlayerFocusDisc), matching: find.byType(AnimatedContainer)),
    );
    expect((disc.decoration! as BoxDecoration).color, MediaColors.gold);
    expect(iconColor(tester), Colors.black);
  });

  testWidgets('D-pad focus inverts the icon and blur restores it', (tester) async {
    await tester.pumpWidget(shell());
    await enterKeyboardMode(tester);
    // The arrow that armed keyboard mode may already have traversed onto the
    // only focusable; start from a known unfocused state.
    node.unfocus();
    await tester.pumpAndSettle();
    expect(iconColor(tester), Colors.white);

    node.requestFocus();
    await tester.pumpAndSettle();
    expect(iconColor(tester), Colors.black);

    node.unfocus();
    await tester.pumpAndSettle();
    expect(iconColor(tester), Colors.white);
  });

  testWidgets('an unavailable control stays dimmed on the disc', (tester) async {
    await tester.pumpWidget(shell(color: Colors.white54, onPressed: null));
    await enterKeyboardMode(tester);

    node.requestFocus();
    await tester.pumpAndSettle();

    final color = iconColor(tester)!;
    expect(color.a, closeTo(Colors.white54.a, 0.01), reason: 'dimming must survive the inversion');
    expect((color.r, color.g, color.b), (0.0, 0.0, 0.0));
  });

  testWidgets('an active control uses the accent color, idle and focused', (tester) async {
    final theme = ThemeData(brightness: Brightness.dark, extensions: const [testMonoTokens]);
    final accent = theme.colorScheme.primary;
    await tester.pumpWidget(shell(isActive: true, theme: theme));
    expect(iconColor(tester), accent);

    await enterKeyboardMode(tester);
    node.requestFocus();
    await tester.pumpAndSettle();
    expect(iconColor(tester), Colors.black);
    final disc = tester.widget<AnimatedContainer>(
      find.descendant(of: find.byType(PlayerFocusDisc), matching: find.byType(AnimatedContainer)),
    );
    expect((disc.decoration! as BoxDecoration).color, accent);
  });

  testWidgets('focus in pointer mode draws no inversion', (tester) async {
    await tester.pumpWidget(shell());

    node.requestFocus();
    await tester.pumpAndSettle();

    expect(node.hasPrimaryFocus, isTrue);
    expect(iconColor(tester), Colors.white, reason: 'focus chrome is a keyboard/D-pad affordance only');
  });
}
