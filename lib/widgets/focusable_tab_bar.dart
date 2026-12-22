import 'package:material_ui/material_ui.dart';

import '../focus/focus_theme.dart';
import '../focus/focusable_chip_mixin.dart';
import '../focus/input_mode_tracker.dart';
import '../theme/mono_tokens.dart';

/// A standard scrollable [TabBar] whose tabs can be focused and driven by a
/// remote or keyboard through each [FocusableTabItem]'s own node and callbacks.
///
/// Pass [controller] to follow a [TabBarView]; otherwise the bar keeps its own
/// and shows [selectedIndex].
class FocusableTabBar extends StatefulWidget {
  final List<FocusableTabItem> tabs;
  final TabController? controller;
  final int selectedIndex;
  final TabBarScrollController? scrollController;

  /// Whether to draw the line under the whole bar. Off inside an app bar's
  /// title, where the line would stop short at the actions.
  final bool showDivider;

  /// Wraps the tab at an index, for example in a context menu.
  final Widget Function(int index, Widget tab)? tabWrapper;

  const FocusableTabBar({
    super.key,
    required this.tabs,
    this.controller,
    this.selectedIndex = 0,
    this.scrollController,
    this.showDivider = true,
    this.tabWrapper,
  });

  @override
  State<FocusableTabBar> createState() => _FocusableTabBarState();
}

class _FocusableTabBarState extends State<FocusableTabBar> with TickerProviderStateMixin {
  final _traversalPolicy = _TabTraversalPolicy();
  TabController? _ownController;

  TabController get _controller => widget.controller ?? _ownController!;

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) _createOwnController();
  }

  void _createOwnController() {
    final count = widget.tabs.length;
    _ownController = TabController(
      length: count,
      initialIndex: count == 0 ? 0 : widget.selectedIndex.clamp(0, count - 1),
      vsync: this,
    );
  }

  @override
  void didUpdateWidget(FocusableTabBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final own = _ownController;
    if (widget.controller != null) {
      own?.dispose();
      _ownController = null;
    } else if (own == null || own.length != widget.tabs.length) {
      own?.dispose();
      _createOwnController();
    } else if (widget.selectedIndex != own.index && widget.selectedIndex < own.length) {
      own.animateTo(widget.selectedIndex);
    }
  }

  @override
  void dispose() {
    _ownController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tabs = widget.tabs;
    if (tabs.isEmpty) return const SizedBox.shrink();
    final wrap = widget.tabWrapper;
    final padding = EdgeInsets.symmetric(horizontal: tabs.any((tab) => tab.topImage != null) ? 8 : 16);

    return FocusTraversalGroup(
      policy: _traversalPolicy,
      child: TabBar(
        controller: _controller,
        scrollController: widget.scrollController,
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        dividerHeight: widget.showDivider ? null : 0,
        // The tabs carry the label padding themselves, so their focus fill and
        // gestures cover the whole tab; the indicator still spans the label.
        labelPadding: EdgeInsets.zero,
        indicatorPadding: padding,
        // FocusableTabItem draws its own focus fill, only during remote or keyboard
        // use. Every other state keeps the default.
        overlayColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.focused) ? Colors.transparent : null,
        ),
        // Each tab's ink response is focusable too. Hand focus that lands there
        // to the tab's own node, which is the one that handles keys.
        onFocusChange: (focused, index) {
          final node = tabs[index].focusNode;
          if (focused && node != null && !node.hasFocus) node.requestFocus();
        },
        onTap: (index) => tabs[index].onSelect(),
        tabs: [
          for (final (index, tab) in tabs.indexed)
            _TabPadding(padding: padding, child: wrap == null ? tab : wrap(index, tab)),
        ],
      ),
    );
  }
}

class _TabPadding extends InheritedWidget {
  final EdgeInsets padding;

  const _TabPadding({required this.padding, required super.child});

  static EdgeInsets of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_TabPadding>()?.padding ?? const EdgeInsets.symmetric(horizontal: 16);

  @override
  bool updateShouldNotify(_TabPadding oldWidget) => padding != oldWidget.padding;
}

/// Leaves out the tabs' ink responses, so the Tab key stops once per tab.
class _TabTraversalPolicy extends ReadingOrderTraversalPolicy {
  @override
  Iterable<FocusNode> sortDescendants(Iterable<FocusNode> descendants, FocusNode currentNode) => super.sortDescendants(
    descendants.where(
      (node) => identical(node, currentNode) || node.context?.findAncestorWidgetOfExactType<FocusableTabItem>() != null,
    ),
    currentNode,
  );
}

/// One tab of a [FocusableTabBar]. Handles:
/// - SELECT key to activate the tab
/// - LEFT/RIGHT arrows to switch between tabs
/// - DOWN arrow to navigate to tab content
/// - BACK key to navigate to sidenav
class FocusableTabItem extends StatefulWidget {
  final String label;

  /// Called on tap or SELECT, also when the tab is already selected.
  final VoidCallback onSelect;

  /// Optional external focus node for programmatic focus control.
  final FocusNode? focusNode;

  /// Called when the user presses LEFT from this tab.
  /// Should switch to the previous tab.
  final VoidCallback? onNavigateLeft;

  /// Called when the user presses RIGHT from this tab.
  /// Should switch to the next tab.
  final VoidCallback? onNavigateRight;

  /// Called when the user presses DOWN from this tab.
  final VoidCallback? onNavigateDown;

  /// Called when the user presses UP from this tab.
  final VoidCallback? onNavigateUp;

  /// Called when the user presses BACK from this tab.
  final VoidCallback? onBack;

  /// Called when the SELECT key is held (no position), and on a touch long
  /// press or right click at a global position.
  final void Function(Offset? position)? onContextMenu;

  /// Optional image to show above the label (e.g. a poster).
  final Widget? topImage;

  const FocusableTabItem({
    super.key,
    required this.label,
    required this.onSelect,
    this.focusNode,
    this.onNavigateLeft,
    this.onNavigateRight,
    this.onNavigateDown,
    this.onNavigateUp,
    this.onBack,
    this.onContextMenu,
    this.topImage,
  });

  @override
  State<FocusableTabItem> createState() => _FocusableTabItemState();
}

class _FocusableTabItemState extends State<FocusableTabItem> with FocusableChipStateMixin<FocusableTabItem> {
  @override
  FocusNode? get widgetFocusNode => widget.focusNode;

  @override
  String get debugLabel => 'tab_${widget.label}';

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    final onContextMenu = widget.onContextMenu;
    return handleChipKeyEvent(
      node,
      event,
      ChipKeyCallbacks(
        onSelect: widget.onSelect,
        onLongPress: onContextMenu == null ? null : () => onContextMenu(null),
        onNavigateLeft: widget.onNavigateLeft,
        onNavigateRight: widget.onNavigateRight,
        onNavigateDown: widget.onNavigateDown,
        onNavigateUp: widget.onNavigateUp,
        onBack: widget.onBack,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topImage = widget.topImage;
    final onContextMenu = widget.onContextMenu;

    Widget content = AnimatedContainer(
      duration: FocusTheme.getAnimationDuration(context),
      curve: Curves.easeOutCubic,
      decoration: FocusTheme.focusBackgroundDecoration(
        context,
        isFocused: isFocused && InputModeTracker.isKeyboardMode(context),
        borderRadius: 0,
      ),
      padding: _TabPadding.of(context),
      child: topImage == null
          ? Tab(text: widget.label)
          : Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                mainAxisSize: .min,
                children: [
                  ClipRRect(borderRadius: BorderRadius.circular(trendyRadius(context, 6)), child: topImage),
                  const SizedBox(height: 6),
                  Text(widget.label),
                ],
              ),
            ),
    );

    if (onContextMenu != null) {
      // Long press and right click only: a tap recognizer here would win over
      // the TabBar's own.
      content = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onLongPressStart: (details) => onContextMenu(details.globalPosition),
        onSecondaryTapUp: (details) => onContextMenu(details.globalPosition),
        child: content,
      );
    }

    return Focus(focusNode: focusNode, onKeyEvent: _handleKeyEvent, child: content);
  }
}
