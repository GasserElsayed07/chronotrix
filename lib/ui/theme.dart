import 'package:material_ui/material_ui.dart';

/// Colors taken from Mind Extension's dark theme.
///
/// The screen stays monochrome: near-black, one border color, no extra chrome.
class ChronoColors {
  static const background = Color(0xFF0F1419);
  static const card = Color(0xFF1A1F2B);
  static const raised = Color(0xFF252D3D);
  static const border = Color(0xFF3A4557);
  static const text = Color(0xFFF5F5F5);
  static const muted = Color(0xFFB8B8B8);
}

ThemeData chronoTheme() {
  const scheme = ColorScheme.dark(
    surface: ChronoColors.background,
    primary: ChronoColors.text,
    onSurface: ChronoColors.text,
  );
  return ThemeData(
    brightness: Brightness.dark,
    scaffoldBackgroundColor: ChronoColors.background,
    colorScheme: scheme,
    dividerColor: ChronoColors.border,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.white10,
  );
}
