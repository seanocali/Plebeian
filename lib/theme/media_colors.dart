import 'package:material_ui/material_ui.dart';

abstract final class MediaColors {
  static const gold = Color(0xFFEDBB63);
  static const red = Color(0xFFC20A26);
  static const track = Color(0xD9110E14);

  static Color focus(BuildContext context) => Theme.of(context).brightness == Brightness.dark ? gold : red;
}
