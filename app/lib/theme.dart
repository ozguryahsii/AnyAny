import 'package:anyany_core/anyany_core.dart';
import 'package:material_ui/material_ui.dart';

const brandIndigo = Color(0xFF3D3BB8);
const brandNight = Color(0xFF1B1A4F);
const brandYellow = Color(0xFFFFC93C);
const brandMint = Color(0xFF7CF5C8);

ThemeData buildTheme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(
    seedColor: brandIndigo,
    brightness: brightness,
  );
  final base = ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    brightness: brightness,
  );
  return base.copyWith(
    scaffoldBackgroundColor: brightness == Brightness.dark
        ? const Color(0xFF13122E)
        : const Color(0xFFF6F5FC),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      isDense: true,
    ),
  );
}

Color riskColor(RiskLevel level, ColorScheme scheme) => switch (level) {
  RiskLevel.high => const Color(0xFFE5484D),
  RiskLevel.medium => const Color(0xFFF59E0B),
  RiskLevel.low => const Color(0xFF3B82F6),
  RiskLevel.none => scheme.outline,
};

Color stateColor(PortState state) => switch (state) {
  PortState.open => const Color(0xFF16A34A),
  PortState.closed => const Color(0xFFE5484D),
  PortState.filtered => const Color(0xFF8B8BA7),
};

const monoStyle = TextStyle(
  fontFamily: 'monospace',
  fontFamilyFallback: ['Menlo', 'Consolas', 'Courier New'],
);
