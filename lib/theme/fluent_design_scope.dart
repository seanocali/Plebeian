import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:material_ui/material_ui.dart';

/// Gives Fluent components the app's current palette and locale inside the
/// shared navigation tree.
class FluentDesignScope extends StatelessWidget {
  const FluentDesignScope({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (fluent.FluentTheme.maybeOf(context) != null) return child;
    final scheme = Theme.of(context).colorScheme;
    return Localizations.override(
      context: context,
      delegates: const [_FluentLocalizationsDelegate()],
      child: fluent.FluentTheme(
        data: fluent.FluentThemeData(
          brightness: scheme.brightness,
          accentColor: fluent.ColorExtension(scheme.primary).toAccentColor(),
          activeColor: scheme.onPrimary,
          inactiveColor: scheme.onSurface,
          scaffoldBackgroundColor: Theme.of(context).scaffoldBackgroundColor,
          cardColor: scheme.surface,
        ),
        child: child,
      ),
    );
  }
}

class _FluentLocalizationsDelegate extends LocalizationsDelegate<fluent.FluentLocalizations> {
  const _FluentLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<fluent.FluentLocalizations> load(Locale locale) {
    final delegate = fluent.FluentLocalizations.delegate;
    return delegate.load(delegate.isSupported(locale) ? locale : const Locale('en'));
  }

  @override
  bool shouldReload(covariant _FluentLocalizationsDelegate old) => false;
}
