import 'package:material_ui/material_ui.dart';

import 'design_language.dart';
import 'mono_tokens.dart';

/// Whether [context] sits under a [StockMaterialTheme] that is in effect, so
/// shared rows drop the app's compact density and grouped cards.
///
/// Carried by the theme itself, so dialogs opened from inside the subtree
/// (which capture the theme) render the same rows.
bool usesStockMaterial(BuildContext context) => Theme.of(context).extension<_StockMaterialMarker>() != null;

/// Renders [child] with Flutter's default Material 3 component themes instead
/// of the app's overrides, keeping only the colour scheme. Cupertino and Fluent
/// pass through unchanged.
class StockMaterialTheme extends StatelessWidget {
  final Widget child;

  const StockMaterialTheme({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    final isMaterial = base.extension<MonoTokens>()?.designLanguage == DesignLanguage.material;
    // Always a Theme, so switching design language keeps the subtree's state.
    return Theme(data: isMaterial ? _stockTheme(base) : base, child: child);
  }

  static ThemeData _stockTheme(ThemeData base) => ThemeData(
    useMaterial3: true,
    platform: base.platform,
    colorScheme: base.colorScheme,
    fontFamilyFallback: base.textTheme.bodyMedium?.fontFamilyFallback,
    // FocusableSlider shows D-pad focus through this theme's handle; the
    // default round thumb would leave a focused slider looking unfocused.
    sliderTheme: base.sliderTheme,
    extensions: [...base.extensions.values, const _StockMaterialMarker()],
  );
}

class _StockMaterialMarker extends ThemeExtension<_StockMaterialMarker> {
  const _StockMaterialMarker();

  @override
  _StockMaterialMarker copyWith() => this;

  @override
  _StockMaterialMarker lerp(covariant _StockMaterialMarker? other, double t) => this;
}
