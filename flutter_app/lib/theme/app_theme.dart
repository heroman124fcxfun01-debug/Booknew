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
    inkBorder: BookTifloColors.neoInkLight,
    hardShadow: BookTifloColors.neoShadowLight,
    paperSurface: BookTifloColors.lightCardSurface,
    secondaryPaper: BookTifloColors.lightSecondarySurface,
    lowerSheetEdge: BookTifloColors.neoPaperEdgeLight,
    accentBlue: BookTifloColors.cobaltBlue,
    subtleBorder: Color(0xFFE5E7EB),
    dividerColor: Color(0xFFF3F4F6),
  );

  static const dark = NeoBrutalistTokens(
    isDark: true,
    inkBorder: BookTifloColors.neoInkDark,
    hardShadow: BookTifloColors.neoShadowDark,
    paperSurface: BookTifloColors.darkCardSurface,
    secondaryPaper: BookTifloColors.darkSecondarySurface,
    lowerSheetEdge: BookTifloColors.neoPaperEdgeDark,
    accentBlue: BookTifloColors.darkBlue,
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

class BookTifloTheme {
  BookTifloTheme._();

  static ThemeData light() {
    const scheme = ColorScheme.light(
      primary: BookTifloColors.cobaltBlue,
      onPrimary: Colors.white,
      primaryContainer: BookTifloColors.cobaltBlueSoft,
      onPrimaryContainer: BookTifloColors.cobaltBlue,
      secondary: BookTifloColors.emeraldGreen,
      onSecondary: Colors.white,
      secondaryContainer: BookTifloColors.emeraldGreenSoft,
      onSecondaryContainer: Color(0xFF1A7F37),
      tertiary: BookTifloColors.amberGold,
      onTertiary: BookTifloColors.amberInk,
      tertiaryContainer: BookTifloColors.amberGoldSoft,
      onTertiaryContainer: Color(0xFFB25E00),
      error: BookTifloColors.coralRed,
      onError: Colors.white,
      errorContainer: BookTifloColors.coralRedSoft,
      onErrorContainer: BookTifloColors.coralRed,
      surface: BookTifloColors.lightCardSurface,
      onSurface: BookTifloColors.lightLabelPrimary,
      surfaceContainerHighest: BookTifloColors.lightSecondarySurface,
      onSurfaceVariant: BookTifloColors.lightLabelSecondary,
      outline: BookTifloColors.lightSeparator,
      outlineVariant: BookTifloColors.lightSeparator,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: scheme,
      scaffoldBackgroundColor: BookTifloColors.lightBackground,
      extensions: const [NeoBrutalistTokens.light],
      splashFactory: InkSparkle.splashFactory,
    );
  }

  static ThemeData dark() {
    const scheme = ColorScheme.dark(
      primary: BookTifloColors.darkBlue,
      onPrimary: Colors.white,
      primaryContainer: BookTifloColors.darkBlueSoft,
      onPrimaryContainer: BookTifloColors.darkBlue,
      secondary: BookTifloColors.darkGreen,
      onSecondary: Colors.black,
      secondaryContainer: BookTifloColors.darkGreenSoft,
      onSecondaryContainer: BookTifloColors.darkGreen,
      tertiary: BookTifloColors.darkOrange,
      onTertiary: Colors.black,
      tertiaryContainer: BookTifloColors.darkOrangeSoft,
      onTertiaryContainer: BookTifloColors.darkOrange,
      error: BookTifloColors.darkRed,
      onError: Colors.white,
      errorContainer: BookTifloColors.darkRedSoft,
      onErrorContainer: BookTifloColors.darkRed,
      surface: BookTifloColors.darkCardSurface,
      onSurface: BookTifloColors.darkLabelPrimary,
      surfaceContainerHighest: BookTifloColors.darkSecondarySurface,
      onSurfaceVariant: BookTifloColors.darkLabelSecondary,
      outline: BookTifloColors.darkSeparator,
      outlineVariant: BookTifloColors.darkSeparator,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: BookTifloColors.darkBackground,
      extensions: const [NeoBrutalistTokens.dark],
      splashFactory: InkSparkle.splashFactory,
    );
  }
}
