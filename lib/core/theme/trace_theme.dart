import 'package:flutter/material.dart';

/// Semantic design tokens supporting calibrated Graphite Slate (dark) and
/// Drafting Paper (light) themes with WCAG AA contrast across every pair.
@immutable
class TraceSemanticColors extends ThemeExtension<TraceSemanticColors> {
  const TraceSemanticColors({
    required this.bg,
    required this.surface,
    required this.surfaceElevated,
    required this.border,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accent,
    required this.onAccent,
    required this.accentSoft,
    required this.onAccentSoft,
    required this.proGold,
    required this.onProGold,
    required this.proGoldBg,
    required this.proGoldBorder,
    required this.success,
    required this.successBg,
    required this.successBorder,
    required this.danger,
  });

  final Color bg;
  final Color surface;
  final Color surfaceElevated;
  final Color border;
  final Color borderStrong;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color accent;
  final Color onAccent;
  final Color accentSoft;
  final Color onAccentSoft;
  final Color proGold;
  final Color onProGold;
  final Color proGoldBg;
  final Color proGoldBorder;
  final Color success;
  final Color successBg;
  final Color successBorder;
  final Color danger;

  static const TraceSemanticColors dark = TraceSemanticColors(
    bg: Color(0xFF0E0E0D),
    surface: Color(0xFF171715),
    surfaceElevated: Color(0xFF232320),
    border: Color(0xFF363631),
    borderStrong: Color(0xFF52514A),
    textPrimary: Color(0xFFF3F2ED),
    textSecondary: Color(0xFFABA89F),
    textMuted: Color(0xFF7B7870),
    accent: Color(0xFFEBE9E2),
    onAccent: Color(0xFF141413),
    accentSoft: Color(0xFF282824),
    onAccentSoft: Color(0xFFF3F2ED),
    proGold: Color(0xFFD6A85C),
    onProGold: Color(0xFF17140E),
    proGoldBg: Color(0xFF231F18),
    proGoldBorder: Color(0xFF52442D),
    success: Color(0xFF3DA86C),
    successBg: Color(0xFF15221B),
    successBorder: Color(0xFF274A36),
    danger: Color(0xFFE06259),
  );

  static const TraceSemanticColors light = TraceSemanticColors(
    bg: Color(0xFFF4F3EE),
    surface: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFE7E4DC),
    border: Color(0xFFD9D5CA),
    borderStrong: Color(0xFFBBB6A8),
    textPrimary: Color(0xFF161614),
    textSecondary: Color(0xFF525049),
    textMuted: Color(0xFF7B786F),
    accent: Color(0xFF161614),
    onAccent: Color(0xFFFFFFFF),
    accentSoft: Color(0xFFE5E2DA),
    onAccentSoft: Color(0xFF161614),
    proGold: Color(0xFF7A5318),
    onProGold: Color(0xFFFFFFFF),
    proGoldBg: Color(0xFFFEF3C7),
    proGoldBorder: Color(0xFFF59E0B),
    success: Color(0xFF1E6E42),
    successBg: Color(0xFFE6F2EB),
    successBorder: Color(0xFFA7D3BA),
    danger: Color(0xFFC23B34),
  );

  @override
  TraceSemanticColors copyWith({
    Color? bg,
    Color? surface,
    Color? surfaceElevated,
    Color? border,
    Color? borderStrong,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? accent,
    Color? onAccent,
    Color? accentSoft,
    Color? onAccentSoft,
    Color? proGold,
    Color? onProGold,
    Color? proGoldBg,
    Color? proGoldBorder,
    Color? success,
    Color? successBg,
    Color? successBorder,
    Color? danger,
  }) {
    return TraceSemanticColors(
      bg: bg ?? this.bg,
      surface: surface ?? this.surface,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      accent: accent ?? this.accent,
      onAccent: onAccent ?? this.onAccent,
      accentSoft: accentSoft ?? this.accentSoft,
      onAccentSoft: onAccentSoft ?? this.onAccentSoft,
      proGold: proGold ?? this.proGold,
      onProGold: onProGold ?? this.onProGold,
      proGoldBg: proGoldBg ?? this.proGoldBg,
      proGoldBorder: proGoldBorder ?? this.proGoldBorder,
      success: success ?? this.success,
      successBg: successBg ?? this.successBg,
      successBorder: successBorder ?? this.successBorder,
      danger: danger ?? this.danger,
    );
  }

  @override
  TraceSemanticColors lerp(covariant TraceSemanticColors? other, double t) {
    if (other is! TraceSemanticColors) return this;
    return TraceSemanticColors(
      bg: Color.lerp(bg, other.bg, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      onAccentSoft: Color.lerp(onAccentSoft, other.onAccentSoft, t)!,
      proGold: Color.lerp(proGold, other.proGold, t)!,
      onProGold: Color.lerp(onProGold, other.onProGold, t)!,
      proGoldBg: Color.lerp(proGoldBg, other.proGoldBg, t)!,
      proGoldBorder: Color.lerp(proGoldBorder, other.proGoldBorder, t)!,
      success: Color.lerp(success, other.success, t)!,
      successBg: Color.lerp(successBg, other.successBg, t)!,
      successBorder: Color.lerp(successBorder, other.successBorder, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
    );
  }
}

extension TraceThemeContext on BuildContext {
  TraceSemanticColors get traceColors =>
      Theme.of(this).extension<TraceSemanticColors>() ??
      (Theme.of(this).brightness == Brightness.dark
          ? TraceSemanticColors.dark
          : TraceSemanticColors.light);
}

/// Android 12+ Material You wallpaper-extracted accent colors.
@immutable
class DynamicWallpaperPalette {
  const DynamicWallpaperPalette({
    required this.preview,
    required this.lightAccent,
    required this.lightAccentSoft,
    required this.lightOnAccentSoft,
    required this.darkAccent,
    required this.darkAccentSoft,
    required this.darkOnAccentSoft,
  });

  final Color preview;
  final Color lightAccent;
  final Color lightAccentSoft;
  final Color lightOnAccentSoft;
  final Color darkAccent;
  final Color darkAccentSoft;
  final Color darkOnAccentSoft;

  factory DynamicWallpaperPalette.fromMap(Map<String, int> map) {
    return DynamicWallpaperPalette(
      preview: Color(map['preview'] ?? 0xFF3B82F6),
      lightAccent: Color(map['lightAccent'] ?? 0xFF2554C7),
      lightAccentSoft: Color(map['lightAccentSoft'] ?? 0xFFE5ECFA),
      lightOnAccentSoft: Color(map['lightOnAccentSoft'] ?? 0xFF0B1F4D),
      darkAccent: Color(map['darkAccent'] ?? 0xFF93C5FD),
      darkAccentSoft: Color(map['darkAccentSoft'] ?? 0xFF1A2B52),
      darkOnAccentSoft: Color(map['darkOnAccentSoft'] ?? 0xFFF3F6FC),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DynamicWallpaperPalette &&
      other.preview == preview &&
      other.lightAccent == lightAccent &&
      other.darkAccent == darkAccent;

  @override
  int get hashCode => Object.hash(preview, lightAccent, darkAccent);
}

class TraceTheme {
  // Studio ink palette constants.
  static const Color brandCobalt = Color(0xFF2554C7);
  static const Color neonCyan = brandCobalt;
  static const Color electricViolet = Color(0xFF5E52B8);
  static const Color coralPulse = Color(0xFFC93B3B);
  static const Color amberGlow = Color(0xFFB86E08);

  static const double cardRadius = 14.0;
  static const double innerRadius = 10.0;

  // Signature Sapphire-Cobalt gradient matching the Trace brand mark for Pro CTAs.
  static const List<Color> proGradient = [
    Color(0xFF3B82F6),
    brandCobalt,
    Color(0xFF1D4ED8),
  ];
  static const Color proButtonInk = Colors.white;

  // Canonical icon scale across toolbars, buttons, list rows, and badges.
  static const double iconSm = 16.0;
  static const double iconMd = 18.0;
  static const double iconChevron = 20.0;
  static const double iconBar = 22.0;

  static const List<Color> presetColors = [
    Color(0xFF2554C7), // Studio Cobalt
    Color(0xFF1F7A54), // Pine Ink
    Color(0xFFB86E08), // Ochre Ink
    Color(0xFFC93B3B), // Carmine Ink
    Color(0xFF6B4EC2), // Plum Ink
    Color(0xFF0E7490), // Slate Teal
    Color(0xFFB84776), // Rosewood
    Color(0xFFFFFFFF), // Monochrome Ink (adapts by brightness)
  ];

  /// Returns an ink color tuned for high legibility on light paper or dark carbon surfaces.
  static Color adaptiveInk(BuildContext context, Color raw) {
    final tc = context.traceColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hsl = HSLColor.fromColor(raw);

    if (!isDark) {
      // Near-white or low-saturation light tones invert cleanly to deep carbon ink.
      if (hsl.lightness > 0.85 && hsl.saturation < 0.25) {
        return tc.textPrimary;
      }
      // Deepen bright pastel/neon colors so drawn gestures stay razor sharp on warm paper.
      final targetL = hsl.lightness > 0.40 ? 0.36 : hsl.lightness;
      final targetS = hsl.saturation > 0.15
          ? hsl.saturation.clamp(0.68, 0.92)
          : hsl.saturation;
      return hsl.withLightness(targetL).withSaturation(targetS).toColor();
    }

    // In dark mode, lift very dark tones so strokes remain crisp on #1B1B18.
    if (hsl.lightness < 0.28 && hsl.saturation < 0.25) {
      return tc.textPrimary;
    }
    if (hsl.lightness < 0.52 && hsl.saturation >= 0.25) {
      return hsl.withLightness(0.58).toColor();
    }
    return raw;
  }

  /// Adds tabular-figures font feature so changing counters never jitter.
  static TextStyle tabular(TextStyle base) => base.copyWith(
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  /// Restrained shadow used strictly for tactile sheets in Light mode.
  static List<BoxShadow> cardShadow(
    BuildContext context, {
    bool prominent = false,
  }) {
    if (Theme.of(context).brightness == Brightness.dark || !prominent) {
      return const [];
    }
    return const [
      BoxShadow(
        color: Color(0x0E161614),
        blurRadius: 18,
        offset: Offset(0, 6),
      ),
    ];
  }

  /// Unified surface container decoration (hairline border, or soft sheet shadow when prominent).
  static BoxDecoration surfaceDecoration(
    BuildContext context, {
    Color? color,
    Color? borderColor,
    double radius = cardRadius,
    double borderWidth = 1.0,
    bool prominent = false,
  }) {
    final tc = context.traceColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return BoxDecoration(
      color: color ?? tc.surface,
      borderRadius: BorderRadius.circular(radius),
      border: prominent && !isDark && borderColor == null
          ? Border.all(
              color: tc.border.withValues(alpha: 0.65),
              width: borderWidth,
            )
          : Border.all(
              color: borderColor ?? tc.border,
              width: borderWidth,
            ),
      boxShadow: cardShadow(context, prominent: prominent),
    );
  }

  static ThemeData dark({DynamicWallpaperPalette? dynamicPalette}) {
    final tc = dynamicPalette == null
        ? TraceSemanticColors.dark
        : TraceSemanticColors.dark.copyWith(
            accent: dynamicPalette.darkAccent,
            onAccent: dynamicPalette.darkAccent.computeLuminance() > 0.45
                ? const Color(0xFF0E0E0D)
                : Colors.white,
            accentSoft: dynamicPalette.darkAccentSoft,
            onAccentSoft: dynamicPalette.darkOnAccentSoft,
          );
    return _build(Brightness.dark, tc);
  }

  static ThemeData light({DynamicWallpaperPalette? dynamicPalette}) {
    final tc = dynamicPalette == null
        ? TraceSemanticColors.light
        : TraceSemanticColors.light.copyWith(
            accent: dynamicPalette.lightAccent,
            onAccent: dynamicPalette.lightAccent.computeLuminance() > 0.45
                ? const Color(0xFF161614)
                : Colors.white,
            accentSoft: dynamicPalette.lightAccentSoft,
            onAccentSoft: dynamicPalette.lightOnAccentSoft,
          );
    return _build(Brightness.light, tc);
  }

  static ThemeData _build(Brightness brightness, TraceSemanticColors tc) {
    final isDark = brightness == Brightness.dark;
    final colorScheme = isDark
        ? ColorScheme.dark(
            primary: tc.accent,
            onPrimary: tc.onAccent,
            primaryContainer: tc.accentSoft,
            onPrimaryContainer: tc.onAccentSoft,
            secondary: electricViolet,
            onSecondary: Colors.white,
            tertiary: tc.proGold,
            onTertiary: tc.onProGold,
            error: tc.danger,
            onError: Colors.black,
            surface: tc.surface,
            onSurface: tc.textPrimary,
            onSurfaceVariant: tc.textSecondary,
            surfaceContainerHighest: tc.surfaceElevated,
            outline: tc.border,
            outlineVariant: tc.borderStrong,
          )
        : ColorScheme.light(
            primary: tc.accent,
            onPrimary: tc.onAccent,
            primaryContainer: tc.accentSoft,
            onPrimaryContainer: tc.onAccentSoft,
            secondary: electricViolet,
            onSecondary: Colors.white,
            tertiary: tc.proGold,
            onTertiary: tc.onProGold,
            error: tc.danger,
            onError: Colors.white,
            surface: tc.surface,
            onSurface: tc.textPrimary,
            onSurfaceVariant: tc.textSecondary,
            surfaceContainerHighest: tc.surfaceElevated,
            outline: tc.border,
            outlineVariant: tc.borderStrong,
          );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: tc.bg,
      colorScheme: colorScheme,
      extensions: [tc],
      dividerColor: tc.border,
      dividerTheme: DividerThemeData(
        color: tc.border,
        thickness: 1,
        space: 1,
      ),
      textTheme: TextTheme(
        headlineMedium: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
          height: 1.2,
          color: tc.textPrimary,
        ),
        titleLarge: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.35,
          height: 1.25,
          color: tc.textPrimary,
        ),
        titleMedium: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.15,
          height: 1.3,
          color: tc.textPrimary,
        ),
        titleSmall: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.1,
          color: tc.textSecondary,
        ),
        bodyMedium: TextStyle(
          fontSize: 14,
          height: 1.45,
          color: tc.textPrimary,
        ),
        bodySmall: TextStyle(
          fontSize: 12.5,
          height: 1.4,
          color: tc.textSecondary,
        ),
        labelLarge: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: tc.textPrimary,
        ),
        labelMedium: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: tc.textSecondary,
        ),
      ),
      cardTheme: CardThemeData(
        color: tc.surface,
        elevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          side: BorderSide(color: tc.border, width: 1),
        ),
      ),
      iconTheme: IconThemeData(color: tc.textPrimary, size: iconBar),
      appBarTheme: AppBarTheme(
        backgroundColor: tc.bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: tc.textPrimary, size: iconBar),
        actionsIconTheme: IconThemeData(color: tc.textPrimary, size: iconBar),
        titleTextStyle: TextStyle(
          fontSize: 21,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.35,
          color: tc.textPrimary,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: tc.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 62,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        indicatorColor: tc.accentSoft,
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 21,
            color: selected ? tc.onAccentSoft : tc.textMuted,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? tc.onAccentSoft : tc.textMuted,
          );
        }),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? tc.surfaceElevated : tc.surface,
        hintStyle: TextStyle(color: tc.textMuted, fontSize: 14),
        labelStyle: TextStyle(color: tc.textSecondary, fontSize: 14),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          borderSide: BorderSide(color: tc.border, width: 1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          borderSide: BorderSide(color: tc.border, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          borderSide: BorderSide(color: tc.accent, width: 1.6),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) return tc.accentSoft;
            return isDark ? tc.surfaceElevated : tc.surface;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) return tc.onAccentSoft;
            return tc.textSecondary;
          }),
          side: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return BorderSide(color: tc.accent.withValues(alpha: 0.4), width: 1);
            }
            return BorderSide(color: tc.border, width: 1);
          }),
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: isDark ? tc.surfaceElevated : tc.surface,
        selectedColor: tc.accentSoft,
        side: BorderSide(color: tc.border, width: 1),
        labelStyle: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: tc.textPrimary,
        ),
        secondaryLabelStyle: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: tc.onAccentSoft,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: tc.accent,
        inactiveTrackColor: tc.borderStrong,
        thumbColor: tc.accent,
        overlayColor: tc.accent.withValues(alpha: 0.14),
        trackHeight: 4,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return tc.onAccent;
          return isDark ? const Color(0xFF9F9C93) : tc.textSecondary;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return tc.accent;
          return isDark ? const Color(0xFF282824) : tc.surfaceElevated;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return tc.accent;
          return tc.borderStrong;
        }),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark ? tc.surfaceElevated : const Color(0xFF0F172A),
        contentTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: isDark
              ? BorderSide(color: tc.borderStrong, width: 1)
              : BorderSide.none,
        ),
        behavior: SnackBarBehavior.floating,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: tc.accent,
          foregroundColor: tc.onAccent,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: tc.textPrimary,
          side: BorderSide(color: tc.borderStrong, width: 1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: tc.accent,
        foregroundColor: tc.onAccent,
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: tc.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: tc.borderStrong, width: 1),
        ),
      ),
    );
  }
}

/// Standardized 36x36 rounded-square icon container across Studio, About, Guide, and Cards.
class TraceIconBox extends StatelessWidget {
  const TraceIconBox({
    super.key,
    required this.icon,
    this.color,
    this.bgColor,
    this.borderColor,
  });

  final IconData icon;
  final Color? color;
  final Color? bgColor;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final tc = context.traceColors;
    final resolvedColor = color ?? tc.textPrimary;
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: bgColor ?? tc.surfaceElevated,
        borderRadius: BorderRadius.circular(TraceTheme.innerRadius),
      ),
      child: Icon(
        icon,
        size: TraceTheme.iconMd,
        color: resolvedColor,
      ),
    );
  }
}

/// Consistent trailing list chevron in muted slate ink.
class TraceChevron extends StatelessWidget {
  const TraceChevron({super.key});

  @override
  Widget build(BuildContext context) {
    return Icon(
      Icons.chevron_right_rounded,
      size: TraceTheme.iconChevron,
      color: context.traceColors.textMuted,
    );
  }
}

enum TraceUnsavedAction { save, discard, keepEditing }

/// Shared unsaved-changes confirmation dialog for editors, builders, and drafts.
Future<TraceUnsavedAction?> showTraceUnsavedDialog(
  BuildContext context, {
  String title = 'Unsaved Changes',
  String message = 'You have unsaved changes. Save before leaving?',
  String primaryLabel = 'Save',
  bool canSave = true,
}) {
  final tc = context.traceColors;
  return showDialog<TraceUnsavedAction>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(TraceUnsavedAction.discard),
          child: Text(
            'Discard',
            style: TextStyle(color: tc.danger, fontWeight: FontWeight.w600),
          ),
        ),
        TextButton(
          onPressed: () =>
              Navigator.of(ctx).pop(TraceUnsavedAction.keepEditing),
          child: const Text('Keep Editing'),
        ),
        if (canSave)
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(TraceUnsavedAction.save),
            child: Text(primaryLabel),
          ),
      ],
    ),
  );
}
