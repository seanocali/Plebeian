import 'package:flutter/foundation.dart';

/// The saved design preference, independent of the light/dark colour palette.
enum DesignLanguage {
  material,
  cupertino,
  fluent,
  auto;

  /// Resolve Auto without overriding the platform used for navigation/input.
  DesignLanguage resolve(TargetPlatform platform) {
    if (this != auto) return this;
    return switch (platform) {
      TargetPlatform.iOS || TargetPlatform.macOS => cupertino,
      TargetPlatform.windows => fluent,
      TargetPlatform.android || TargetPlatform.linux || TargetPlatform.fuchsia => material,
    };
  }
}
