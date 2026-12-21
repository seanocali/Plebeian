import 'package:cupertino_ui/cupertino_ui.dart' as cupertino;
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:material_ui/material_ui.dart';
import '../theme/design_language.dart';
import '../theme/fluent_design_scope.dart';
import '../theme/mono_tokens.dart';
import '../theme/stock_material_theme.dart';
import '../utils/platform_detector.dart';
import 'app_icon.dart';

/// Standard settings-option title style, for group children that are not a
/// [ListTile] (segmented controls, sliders) and so don't inherit its
/// typography.
///
/// The app renders every row compactly — [ThemeData.listTileTheme] sets
/// `dense: true` and the `Focusable*ListTile`s default to it — and Flutter
/// draws a dense [ListTile] title at 13. Match that so a settings page reads
/// as one family instead of one size per row type. Under a
/// [StockMaterialTheme] the rows are not dense, so neither is this.
TextStyle? settingsOptionTitleStyle(BuildContext context) =>
    tokens(context).designLanguage == DesignLanguage.material && !usesStockMaterial(context)
    ? Theme.of(context).textTheme.bodyLarge?.copyWith(fontSize: 13)
    : Theme.of(context).textTheme.bodyLarge;

/// Icon colour matching a stock [ListTile]'s leading icon, for the same
/// non-[ListTile] children. Null leaves the inherited icon colour.
Color? settingsOptionIconColor(BuildContext context) =>
    usesStockMaterial(context) ? Theme.of(context).colorScheme.onSurfaceVariant : null;

class SettingsSectionHeader extends StatelessWidget {
  final String title;

  const SettingsSectionHeader(this.title, {super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = tokens(context);
    final style = usesStockMaterial(context)
        ? theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary)
        : t.designLanguage == DesignLanguage.material
        ? theme.textTheme.labelLarge?.copyWith(color: t.textMuted, fontWeight: .w600)
        : theme.textTheme.titleMedium?.copyWith(fontWeight: .w600);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
      child: Text(title, style: style),
    );
  }
}

/// Settings section with an optional [SettingsSectionHeader] above. Under a
/// [StockMaterialTheme] rows are flat and full width. Elsewhere Material uses
/// connected cards, Cupertino uses an inset grouped list, and Fluent
/// uses individually bordered cards.
///
/// Corner shapes are computed from the child list index, so conditional tiles
/// MUST be excluded with `if (...)` at list-build time. A child that renders
/// `SizedBox.shrink()` still occupies a corner slot and corrupts the group's
/// shape; hoist its condition (or wrap the whole group in a SettingsBuilder).
///
/// Each item is a shaped [Material] so the tiles' native ink focus/hover
/// highlight paints clipped inside the card — that is the d-pad focus visual
/// (background focus). The group adds no [Focus] nodes of its own; traversal
/// order and externally-owned tile focus nodes are untouched.
///
/// Children inherit the compact row geometry the `Focusable*ListTile`s default
/// to, so a plain [ListTile] used as a non-interactive info row lines up with
/// its interactive siblings instead of standing 11px taller.
class SettingsGroup extends StatelessWidget {
  final String? title;
  final List<Widget> children;

  /// Inset of the cards; flat stock Material rows ignore it.
  final EdgeInsetsGeometry margin;

  const SettingsGroup({
    super.key,
    this.title,
    required this.children,
    this.margin = const EdgeInsets.symmetric(horizontal: 16),
  });

  @override
  Widget build(BuildContext context) {
    final t = tokens(context);
    if (usesStockMaterial(context)) {
      return Column(
        crossAxisAlignment: .start,
        children: [
          if (title != null) SettingsSectionHeader(title!),
          // Own Material so row ink is clipped to the scroll view.
          Material(
            type: MaterialType.transparency,
            child: Column(children: children),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: .start,
      children: [
        if (title != null) SettingsSectionHeader(title!),
        ListTileTheme.merge(
          visualDensity: PlatformDetector.isAutomotive() || t.designLanguage != DesignLanguage.material
              ? VisualDensity.standard
              : const VisualDensity(vertical: -3),
          child: switch (t.designLanguage) {
            DesignLanguage.cupertino => _buildCupertino(t),
            DesignLanguage.fluent => _buildFluent(t),
            _ => _buildMaterial(context, t),
          },
        ),
      ],
    );
  }

  Widget _buildMaterial(BuildContext context, MonoTokens t) => Padding(
    padding: margin,
    child: Column(
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) SizedBox(height: t.groupGap),
          Material(
            color: t.surface,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(borderRadius: groupItemRadii(context, i, children.length)),
            child: children[i],
          ),
        ],
      ],
    ),
  );

  Widget _buildCupertino(MonoTokens t) => children.isEmpty
      ? const SizedBox.shrink()
      : cupertino.CupertinoListSection.insetGrouped(
          margin: margin,
          topMargin: 0,
          backgroundColor: t.bg,
          separatorColor: t.outline,
          decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(t.radiusLg)),
          children: [for (final child in children) Material(type: MaterialType.transparency, child: child)],
        );

  Widget _buildFluent(MonoTokens t) => FluentDesignScope(
    child: Padding(
      padding: margin,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) SizedBox(height: t.groupGap),
            fluent.Card(
              padding: EdgeInsets.zero,
              backgroundColor: t.surface,
              borderColor: t.outline,
              borderRadius: BorderRadius.circular(t.radiusLg),
              child: Material(
                type: MaterialType.transparency,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(t.radiusLg)),
                child: children[i],
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

/// A setting with a label + icon row and a full-width button group below.
/// Used for settings with 2-3 short options.
class SegmentedSetting<T> extends StatelessWidget {
  final IconData icon;
  final String title;
  final List<ButtonSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onChanged;

  const SegmentedSetting({
    super.key,
    required this.icon,
    required this.title,
    required this.segments,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: .start,
        children: [
          Row(
            children: [
              AppIcon(icon, fill: 1, color: settingsOptionIconColor(context)),
              const SizedBox(width: 16),
              Text(title, style: settingsOptionTitleStyle(context)),
            ],
          ),
          const SizedBox(height: 12),
          SegmentedButton<T>(
            segments: segments,
            selected: {selected},
            expandedInsets: EdgeInsets.zero,
            onSelectionChanged: (selection) => onChanged(selection.single),
          ),
        ],
      ),
    );
  }
}
