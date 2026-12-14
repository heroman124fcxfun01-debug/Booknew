import 'package:flutter/material.dart';
import 'app_colors.dart';

/// Theme extension providing Swiss Neo-Brutalist 3D Paper & Bookbinder tokens.
@immutable
class NeoBrutalistTokens extends ThemeExtension<NeoBrutalistTokens> {
  const NeoBrutalistTokens({
    required this.isDark,
    required this.inkBorder,
    required this.hardShadow,
    required this.paperSurface,
    required this.secondaryPaper,
    required this.lowerSheetEdge,
    required this.accentBlue,
    required this.subtleBorder,
    required this.dividerColor,
  });

  final bool isDark;
  final Color inkBorder;
  final Color hardShadow;
  final Color paperSurface;
  final Color secondaryPaper;
  final Color lowerSheetEdge;
  final Color accentBlue;
  final Color subtleBorder;
  final Color dividerColor;

  static const light = NeoBrutalistTokens(
    isDark: false,
    inkBorder: BooknewColors.neoInkLight,
    hardShadow: BooknewColors.neoShadowLight,
    paperSurface: BooknewColors.lightCardSurface,
    secondaryPaper: BooknewColors.lightSecondarySurface,
    lowerSheetEdge: BooknewColors.neoPaperEdgeLight,
    accentBlue: BooknewColors.cobaltBlue,
    subtleBorder: Color(0xFFE5E7EB),
    dividerColor: Color(0xFFF3F4F6),
  );

  static const dark = NeoBrutalistTokens(
    isDark: true,
    inkBorder: BooknewColors.neoInkDark,
    hardShadow: BooknewColors.neoShadowDark,
    paperSurface: BooknewColors.darkCardSurface,
    secondaryPaper: BooknewColors.darkSecondarySurface,
    lowerSheetEdge: BooknewColors.neoPaperEdgeDark,
    accentBlue: BooknewColors.darkBlue,
    subtleBorder: Color(0xFF2C2C2E),
    dividerColor: Color(0xFF262629),
  );

  @override
  NeoBrutalistTokens copyWith({
    bool? isDark,
    Color? inkBorder,
    Color? hardShadow,
    Color? paperSurface,
    Color? secondaryPaper,
    Color? lowerSheetEdge,
    Color? accentBlue,
    Color? subtleBorder,
    Color? dividerColor,
  }) {
    return NeoBrutalistTokens(
      isDark: isDark ?? this.isDark,
      inkBorder: inkBorder ?? this.inkBorder,
      hardShadow: hardShadow ?? this.hardShadow,
      paperSurface: paperSurface ?? this.paperSurface,
      secondaryPaper: secondaryPaper ?? this.secondaryPaper,
      lowerSheetEdge: lowerSheetEdge ?? this.lowerSheetEdge,
      accentBlue: accentBlue ?? this.accentBlue,
      subtleBorder: subtleBorder ?? this.subtleBorder,
      dividerColor: dividerColor ?? this.dividerColor,
    );
  }

  @override
  NeoBrutalistTokens lerp(ThemeExtension<NeoBrutalistTokens>? other, double t) {
    if (other is! NeoBrutalistTokens) return this;
    return NeoBrutalistTokens(
      isDark: t < 0.5 ? isDark : other.isDark,
      inkBorder: Color.lerp(inkBorder, other.inkBorder, t)!,
      hardShadow: Color.lerp(hardShadow, other.hardShadow, t)!,
      paperSurface: Color.lerp(paperSurface, other.paperSurface, t)!,
      secondaryPaper: Color.lerp(secondaryPaper, other.secondaryPaper, t)!,
      lowerSheetEdge: Color.lerp(lowerSheetEdge, other.lowerSheetEdge, t)!,
      accentBlue: Color.lerp(accentBlue, other.accentBlue, t)!,
      subtleBorder: Color.lerp(subtleBorder, other.subtleBorder, t)!,
      dividerColor: Color.lerp(dividerColor, other.dividerColor, t)!,
    );
  }
}

extension NeoThemeContext on BuildContext {
  NeoBrutalistTokens get neo =>
      Theme.of(this).extension<NeoBrutalistTokens>() ?? NeoBrutalistTokens.light;
}

class BooknewTheme {
  BooknewTheme._();

  static ChipThemeData _neoChips(ColorScheme scheme, Color ink) =>
      ChipThemeData(
        backgroundColor: scheme.surface,
        selectedColor: scheme.surfaceContainerHighest,
        elevation: 3,
        pressElevation: 1,
        shadowColor: ink,
        side: BorderSide(color: ink, width: 1.4),
        shape: const StadiumBorder(),
      );

  static SwitchThemeData _neoSwitch(Color ink) => SwitchThemeData(
        thumbColor: const WidgetStatePropertyAll(Color(0xFFF4F2EE)),
        trackOutlineColor: WidgetStatePropertyAll(ink.withValues(alpha: 0.4)),
      );

  static ThemeData light() {
    const scheme = ColorScheme.light(
      primary: BooknewColors.cobaltBlue,
      onPrimary: Colors.white,
      primaryContainer: BooknewColors.cobaltBlueSoft,
      onPrimaryContainer: BooknewColors.cobaltBlue,
      secondary: BooknewColors.emeraldGreen,
      onSecondary: Colors.white,
      secondaryContainer: BooknewColors.emeraldGreenSoft,
      onSecondaryContainer: Color(0xFF1A7F37),
      tertiary: BooknewColors.amberGold,
      onTertiary: BooknewColors.amberInk,
      tertiaryContainer: BooknewColors.amberGoldSoft,
      onTertiaryContainer: Color(0xFFB25E00),
      error: BooknewColors.coralRed,
      onError: Colors.white,
      errorContainer: BooknewColors.coralRedSoft,
      onErrorContainer: BooknewColors.coralRed,
      surface: BooknewColors.lightCardSurface,
      onSurface: BooknewColors.lightLabelPrimary,
      surfaceContainerHighest: BooknewColors.lightSecondarySurface,
      onSurfaceVariant: BooknewColors.lightLabelSecondary,
      outline: BooknewColors.lightSeparator,
      outlineVariant: BooknewColors.lightSeparator,
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: 'BeVietnamPro',
      brightness: Brightness.light,
      colorScheme: scheme,
      scaffoldBackgroundColor: BooknewColors.lightBackground,
      extensions: const [NeoBrutalistTokens.light],
      splashFactory: InkSparkle.splashFactory,
      chipTheme: _neoChips(scheme, NeoBrutalistTokens.light.inkBorder),
      switchTheme: _neoSwitch(NeoBrutalistTokens.light.inkBorder),
      sliderTheme: const SliderThemeData(
        trackHeight: 8,
        thumbShape: RoundSliderThumbShape(enabledThumbRadius: 12, elevation: 4),
      ),
    );
  }

  static ThemeData dark() {
    const scheme = ColorScheme.dark(
      primary: BooknewColors.darkBlue,
      onPrimary: Colors.white,
      primaryContainer: BooknewColors.darkBlueSoft,
      onPrimaryContainer: BooknewColors.darkBlue,
      secondary: BooknewColors.darkGreen,
      onSecondary: Colors.black,
      secondaryContainer: BooknewColors.darkGreenSoft,
      onSecondaryContainer: BooknewColors.darkGreen,
      tertiary: BooknewColors.darkOrange,
      onTertiary: Colors.black,
      tertiaryContainer: BooknewColors.darkOrangeSoft,
      onTertiaryContainer: BooknewColors.darkOrange,
      error: BooknewColors.darkRed,
      onError: Colors.white,
      errorContainer: BooknewColors.darkRedSoft,
      onErrorContainer: BooknewColors.darkRed,
      surface: BooknewColors.darkCardSurface,
      onSurface: BooknewColors.darkLabelPrimary,
      surfaceContainerHighest: BooknewColors.darkSecondarySurface,
      onSurfaceVariant: BooknewColors.darkLabelSecondary,
      outline: BooknewColors.darkSeparator,
      outlineVariant: BooknewColors.darkSeparator,
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: 'BeVietnamPro',
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: BooknewColors.darkBackground,
      extensions: const [NeoBrutalistTokens.dark],
      splashFactory: InkSparkle.splashFactory,
      chipTheme: _neoChips(scheme, NeoBrutalistTokens.dark.inkBorder),
      switchTheme: _neoSwitch(NeoBrutalistTokens.dark.inkBorder),
      sliderTheme: const SliderThemeData(
        trackHeight: 8,
        thumbShape: RoundSliderThumbShape(enabledThumbRadius: 12, elevation: 4),
      ),
    );
  }
}
