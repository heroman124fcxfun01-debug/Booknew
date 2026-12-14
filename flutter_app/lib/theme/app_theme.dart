import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'app_colors.dart';
import 'neo_shapes.dart';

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

  /// Áp kiểu nổi khối cho mọi nút, chip, ô nhập, hộp thoại và bảng.
  static ThemeData _raised(ThemeData base, NeoBrutalistTokens neo) {
    final cs = base.colorScheme;
    final ink = neo.inkBorder;
    final side = BorderSide(color: ink, width: 1.5);
    NeoRaisedBorder shape(double radius) => NeoRaisedBorder(
          shadow: ink,
          radius: BorderRadius.circular(radius),
          side: side,
        );
    ButtonStyle button({Color? fill, double radius = 999}) => ButtonStyle(
          shape: WidgetStatePropertyAll(shape(radius)),
          side: WidgetStatePropertyAll(side),
          elevation: const WidgetStatePropertyAll(0),
          backgroundColor:
              fill == null ? null : WidgetStatePropertyAll(fill),
        );
    NeoInputBorder field(Color color, double width) => NeoInputBorder(
          shadow: ink,
          borderSide: BorderSide(color: color, width: width),
        );

    return base.copyWith(
      // Trang mới trượt ngang vào, trang cũ lùi ra.
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: CupertinoPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      }),
      // Icon không ghi cỡ riêng sẽ nhỏ gọn, không lấn vào góc bo.
      iconTheme: base.iconTheme.copyWith(size: 20),
      // Chữ và icon trong khung chừa lề khỏi góc bo.
      listTileTheme: const ListTileThemeData(
        contentPadding: EdgeInsets.symmetric(horizontal: 14),
        horizontalTitleGap: 10,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: cs.surface,
        selectedColor: neo.isDark ? const Color(0xFF6B4E00) : cs.tertiary,
        elevation: 0,
        pressElevation: 0,
        side: side,
        shape: shape(999),
      ),
      textButtonTheme: TextButtonThemeData(style: button(fill: cs.surface)),
      outlinedButtonTheme:
          OutlinedButtonThemeData(style: button(fill: cs.surface)),
      filledButtonTheme: FilledButtonThemeData(style: button()),
      elevatedButtonTheme: ElevatedButtonThemeData(style: button()),
      iconButtonTheme: IconButtonThemeData(
        style: button(fill: cs.surface).copyWith(
          minimumSize: const WidgetStatePropertyAll(Size(34, 34)),
          padding: const WidgetStatePropertyAll(EdgeInsets.zero),
          iconSize: const WidgetStatePropertyAll(18),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
      cardTheme: base.cardTheme.copyWith(
          color: cs.surface, elevation: 0, shape: shape(14)),
      dialogTheme: base.dialogTheme.copyWith(
          backgroundColor: neo.paperSurface, elevation: 0, shape: shape(18)),
      popupMenuTheme: PopupMenuThemeData(
          color: neo.paperSurface, elevation: 0, shape: shape(16)),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: neo.paperSurface,
        modalBackgroundColor: neo.paperSurface,
        elevation: 0,
        modalElevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius:
              const BorderRadius.vertical(top: Radius.circular(22)),
          side: BorderSide(color: ink, width: 1.8),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: cs.surface,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        border: field(ink, 1.5),
        enabledBorder: field(ink, 1.5),
        focusedBorder: field(cs.primary, 2),
        errorBorder: field(cs.error, 1.5),
        focusedErrorBorder: field(cs.error, 2),
        disabledBorder: field(ink.withValues(alpha: 0.3), 1.2),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: const CircleBorder(),
        side: side,
      ),
    );
  }

  static SwitchThemeData _neoSwitch(Color ink) => SwitchThemeData(
        thumbColor: const WidgetStatePropertyAll(Color(0xFFF4F2EE)),
        trackOutlineColor: WidgetStatePropertyAll(ink.withValues(alpha: 0.4)),
      );

  // Dựng một lần: tạo mới mỗi lần vẽ lại làm Flutter chạy lại hiệu ứng đổi
  // theme cho toàn app, gây đơ giật.
  static final ThemeData _lightTheme = _buildLight();
  static final ThemeData _darkTheme = _buildDark();
  static ThemeData light() => _lightTheme;
  static ThemeData dark() => _darkTheme;

  static ThemeData _buildLight() {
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

    final base = ThemeData(
      useMaterial3: true,
      fontFamily: 'BeVietnamPro',
      brightness: Brightness.light,
      colorScheme: scheme,
      scaffoldBackgroundColor: BooknewColors.lightBackground,
      extensions: const [NeoBrutalistTokens.light],
      splashFactory: InkSparkle.splashFactory,
      switchTheme: _neoSwitch(NeoBrutalistTokens.light.inkBorder),
      sliderTheme: const SliderThemeData(
        trackHeight: 8,
        thumbShape: RoundSliderThumbShape(enabledThumbRadius: 12, elevation: 4),
      ),
    );
    return _raised(base, NeoBrutalistTokens.light);
  }

  static ThemeData _buildDark() {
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

    final base = ThemeData(
      useMaterial3: true,
      fontFamily: 'BeVietnamPro',
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: BooknewColors.darkBackground,
      extensions: const [NeoBrutalistTokens.dark],
      splashFactory: InkSparkle.splashFactory,
      switchTheme: _neoSwitch(NeoBrutalistTokens.dark.inkBorder),
      sliderTheme: const SliderThemeData(
        trackHeight: 8,
        thumbShape: RoundSliderThumbShape(enabledThumbRadius: 12, elevation: 4),
      ),
    );
    return _raised(base, NeoBrutalistTokens.dark);
  }
}
