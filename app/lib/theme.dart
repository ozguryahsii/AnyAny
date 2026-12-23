import 'package:anyany_core/anyany_core.dart';
import 'package:material_ui/material_ui.dart';

// AnyAny paleti maskottan gelir: çivit gövde, sarı yüz, nane rengi sinyal.
// Koyu tema bir radar ekranı gibi çalışır: gece mavisi zemin, sarı tarama.

const brandIndigo = Color(0xFF3D3BB8);
const brandNight = Color(0xFF1B1A4F);
const brandYellow = Color(0xFFFFC93C);
const brandMint = Color(0xFF6EF0C2);

/// Koyu zemin: nötr siyah değil, gece çivitisi.
const _nightBg = Color(0xFF12113F);
const _nightPanel = Color(0xFF1C1B57);
const _nightLine = Color(0xFF34338A);

/// Açık zemin: çivite çalan kâğıt beyazı.
const _paperBg = Color(0xFFF3F2FF);
const _paperLine = Color(0xFFD9D8F2);

const uiFont = 'Sora';
const _monoFont = 'LeagueMono';
const wideFont = 'LeagueMonoWide';

/// Radar ve diğer çizimlerin ortak renkleri.
class RadarColors {
  const RadarColors({
    required this.ring,
    required this.sweep,
    required this.blip,
    required this.label,
  });

  final Color ring;
  final Color sweep;
  final Color blip;
  final Color label;

  static RadarColors of(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return dark
        ? const RadarColors(
            ring: _nightLine,
            sweep: brandYellow,
            blip: brandMint,
            label: Color(0xFFB9B8E8),
          )
        : const RadarColors(
            ring: _paperLine,
            sweep: brandIndigo,
            blip: Color(0xFF0E9F6E),
            label: Color(0xFF5B5A8C),
          );
  }
}

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: brandIndigo,
        brightness: brightness,
      ).copyWith(
        primary: dark ? brandYellow : brandIndigo,
        onPrimary: dark ? brandNight : Colors.white,
        secondaryContainer: dark ? _nightLine : const Color(0xFFE3E2FA),
        onSecondaryContainer: dark ? Colors.white : brandNight,
        surface: dark ? _nightBg : _paperBg,
        surfaceContainerLowest: dark ? _nightBg : Colors.white,
        surfaceContainerLow: dark ? _nightPanel : Colors.white,
        surfaceContainer: dark ? _nightPanel : Colors.white,
        surfaceContainerHigh: dark ? const Color(0xFF242366) : Colors.white,
        surfaceContainerHighest: dark
            ? const Color(0xFF2B2A72)
            : const Color(0xFFE9E8FA),
        onSurface: dark ? const Color(0xFFF1F0FF) : brandNight,
        onSurfaceVariant: dark
            ? const Color(0xFFB9B8E8)
            : const Color(0xFF5B5A8C),
        outline: dark ? const Color(0xFF6A69B8) : const Color(0xFF9897C4),
        outlineVariant: dark ? _nightLine : _paperLine,
      );

  final base = ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    brightness: brightness,
    fontFamily: uiFont,
  );
  final text = base.textTheme.apply(
    bodyColor: scheme.onSurface,
    displayColor: scheme.onSurface,
  );

  return base.copyWith(
    scaffoldBackgroundColor: scheme.surface,
    textTheme: text.copyWith(
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      titleSmall: text.titleSmall?.copyWith(fontWeight: FontWeight.w600),
      bodySmall: text.bodySmall?.copyWith(
        color: scheme.onSurfaceVariant,
        height: 1.45,
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        fontFamily: uiFont,
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: scheme.onSurface,
      ),
    ),
    // Büyük paneller yumuşak, liste kartları daha sıkı köşeli: hiyerarşi.
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerLow,
      isDense: true,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: scheme.primary, width: 2),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      side: BorderSide(color: scheme.outlineVariant),
      shape: const StadiumBorder(),
      labelStyle: TextStyle(fontFamily: uiFont, color: scheme.onSurface),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: dark ? _nightPanel : Colors.white,
      surfaceTintColor: Colors.transparent,
      indicatorColor: dark ? brandYellow : brandIndigo,
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          color: s.contains(WidgetState.selected)
              ? (dark ? brandNight : Colors.white)
              : scheme.onSurfaceVariant,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontFamily: uiFont,
          fontSize: 12,
          fontWeight: s.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w400,
          color: scheme.onSurface,
        ),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: dark ? _nightPanel : Colors.white,
      indicatorColor: dark ? brandYellow : brandIndigo,
      selectedIconTheme: IconThemeData(color: dark ? brandNight : Colors.white),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? const Color(0xFF2B2A72) : brandNight,
      contentTextStyle: const TextStyle(
        fontFamily: uiFont,
        color: Colors.white,
      ),
      actionTextColor: brandYellow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant),
  );
}

Color riskColor(RiskLevel level, ColorScheme scheme) => switch (level) {
  RiskLevel.high => const Color(0xFFFF5C6C),
  RiskLevel.medium => const Color(0xFFFFA63D),
  RiskLevel.low => const Color(0xFF5B8CFF),
  RiskLevel.none => scheme.outline,
};

Color stateColor(PortState state) => switch (state) {
  PortState.open => const Color(0xFF1FBF84),
  PortState.closed => const Color(0xFFFF5C6C),
  PortState.filtered => const Color(0xFF8B8BA7),
};

/// IP adresleri, portlar ve sayılar için eş aralıklı yazı.
const monoStyle = TextStyle(
  fontFamily: _monoFont,
  fontFamilyFallback: ['Menlo', 'Consolas', 'Courier New', 'monospace'],
);
