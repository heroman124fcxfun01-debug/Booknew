import 'package:flutter/material.dart';
import '../../features/settings/data/app_appearance.dart';
import '../../features/settings/widgets/app_background.dart';
import 'app_colors.dart';
import 'neo_shapes.dart';
import 'neo_style.dart';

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
    this.style = NeoStyle.goc,
  });

  final NeoStyle style;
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

  /// Nền đặc cho hộp thoại và bảng trượt, kể cả khi người dùng để bảng trong.
  Color get solidPaper => paperSurface.withValues(alpha: 1);
  Color get solidSecondary => secondaryPaper.withValues(alpha: 1);

  /// Màu bóng đổ: bảng càng trong thì bóng càng nhạt để không lộ qua mặt bảng.
  Color get dropInk => style != NeoStyle.goc
      ? Colors.transparent
      : inkBorder.withValues(
          alpha: inkBorder.a * paperSurface.a * paperSurface.a * paperSurface.a);

  bool get isGoc => style == NeoStyle.goc;

  /// Bán kính bo góc theo phong cách (hình viên thuốc: >= 100).
  double r(double radius) {
    switch (style) {
      case NeoStyle.goc:
        return radius;
      case NeoStyle.ios:
        return radius >= 100 ? radius : radius * 1.4;
      case NeoStyle.eink:
        return radius >= 100 ? 10 : radius * 0.3;
      case NeoStyle.lumia:
        return 0;
    }
  }

  /// Độ dày viền theo phong cách.
  double get borderW {
    switch (style) {
      case NeoStyle.goc:
        return 1.5;
      case NeoStyle.ios:
        return 0.0;
      case NeoStyle.eink:
        return 2.2;
      case NeoStyle.lumia:
        return 0;
    }
  }

  BorderSide get side => borderW <= 0
      ? BorderSide.none
      : BorderSide(color: inkBorder, width: borderW);

  /// Bóng của khối nổi: cứng (gốc), mềm (iOS), không có (E-ink, Lumia).
  List<BoxShadow>? get blockShadow {
    switch (style) {
      case NeoStyle.goc:
        return [BoxShadow(color: dropInk, offset: const Offset(2, 3))];
      case NeoStyle.ios:
        return [
          BoxShadow(
              color: Color(isDark ? 0x55000000 : 0x14000000),
              blurRadius: 22,
              offset: const Offset(0, 6)),
        ];
      case NeoStyle.eink:
      case NeoStyle.lumia:
        return null;
    }
  }

  /// Đổi màu và nét theo phong cách. Gốc giữ nguyên.
  NeoBrutalistTokens withStyle(NeoStyle s) {
    switch (s) {
      case NeoStyle.goc:
        return this;
      case NeoStyle.ios:
        return copyWith(
          style: s,
          inkBorder: isDark ? const Color(0x1AFFFFFF) : const Color(0x0F000000),
          hardShadow: Colors.transparent,
          paperSurface:
              isDark ? const Color(0xFF1C1C1E) : const Color(0xFFFFFFFF),
          secondaryPaper:
              isDark ? const Color(0xFF2C2C2E) : const Color(0xFFF2F2F7),
          accentBlue:
              isDark ? const Color(0xFF0A84FF) : const Color(0xFF007AFF),
        );
      case NeoStyle.eink:
        return copyWith(
          style: s,
          inkBorder: isDark ? Colors.white : Colors.black,
          hardShadow: Colors.transparent,
          paperSurface: isDark ? Colors.black : Colors.white,
          secondaryPaper:
              isDark ? const Color(0xFF1C1C1C) : const Color(0xFFEDEDED),
          accentBlue: isDark ? Colors.white : Colors.black,
        );
      case NeoStyle.lumia:
        return copyWith(
          style: s,
          inkBorder: Colors.transparent,
          hardShadow: Colors.transparent,
          paperSurface:
              isDark ? const Color(0xFF1F1F1F) : const Color(0xFFE6E6E6),
          secondaryPaper:
              isDark ? const Color(0xFF2E2E2E) : const Color(0xFFD2D2D2),
          accentBlue:
              isDark ? const Color(0xFF3AA0F0) : const Color(0xFF0078D7),
        );
    }
  }

  /// Bản trong suốt của các bảng theo mức người dùng chọn.
  NeoBrutalistTokens translucent(double opacity) => opacity >= 1
      ? this
      : copyWith(
          paperSurface: paperSurface.withValues(alpha: opacity),
          secondaryPaper: secondaryPaper.withValues(alpha: opacity),
          lowerSheetEdge: lowerSheetEdge.withValues(alpha: opacity),
          hardShadow:
              hardShadow.withValues(alpha: opacity * opacity * opacity),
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
    NeoStyle? style,
  }) {
    return NeoBrutalistTokens(
      style: style ?? this.style,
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
      style: t < 0.5 ? style : other.style,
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
    final side = neo.side;
    NeoRaisedBorder shape(double radius) => NeoRaisedBorder(
          shadow: neo.isGoc ? ink : Colors.transparent,
          radius: BorderRadius.circular(neo.r(radius)),
          offset: neo.isGoc ? const Offset(2, 3) : Offset.zero,
          glass: neo.style == NeoStyle.ios,
          dark: neo.isDark,
          side: neo.style == NeoStyle.ios ? BorderSide.none : side,
        );
    ButtonStyle button({Color? fill, double radius = 999}) => ButtonStyle(
          shape: WidgetStatePropertyAll(shape(radius)),
          side: WidgetStatePropertyAll(side),
          elevation: const WidgetStatePropertyAll(0),
          backgroundColor:
              fill == null ? null : WidgetStatePropertyAll(fill),
        );
    NeoInputBorder field(Color color, double width) => NeoInputBorder(
          shadow: neo.isGoc ? ink : Colors.transparent,
          radius: neo.r(12),
          borderSide: neo.isGoc
              ? BorderSide(color: color, width: width)
              : (color == ink
                  ? neo.side
                  : BorderSide(
                      color: color,
                      width: width <= 1.5
                          ? (neo.borderW > 1 ? neo.borderW : 1.0)
                          : 2)),
        );

    return base.copyWith(
      // Trang mới trượt ngang vào, trang cũ lùi ra; mỗi trang mang nền riêng.
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: BackdropTransitionsBuilder(),
        TargetPlatform.iOS: BackdropTransitionsBuilder(),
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
          backgroundColor: neo.solidPaper, elevation: 0, shape: shape(18)),
      popupMenuTheme: PopupMenuThemeData(
          color: neo.solidPaper, elevation: 0, shape: shape(16)),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: neo.solidPaper,
        modalBackgroundColor: neo.solidPaper,
        elevation: 0,
        modalElevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(neo.r(22))),
          side: neo.isGoc ? BorderSide(color: ink, width: 1.8) : neo.side,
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

  /// Bảng màu theo phong cách (gốc giữ nguyên).
  static ColorScheme _styled(ColorScheme cs, NeoBrutalistTokens t) {
    switch (t.style) {
      case NeoStyle.goc:
        return cs;
      case NeoStyle.ios:
        return cs.copyWith(
          primary: t.accentBlue,
          surface: t.paperSurface,
          // Thanh chọn nằm trên nền xám nhóm: đậm hơn nền một nấc mới thấy.
          surfaceContainerHighest:
              t.isDark ? const Color(0xFF1C1C1E) : const Color(0xFFE3E3E8),
          onSurfaceVariant:
              t.isDark ? const Color(0xFF98989D) : const Color(0xFF8E8E93),
        );
      case NeoStyle.eink:
        return cs.copyWith(
          primary: t.isDark ? Colors.white : Colors.black,
          onPrimary: t.isDark ? Colors.black : Colors.white,
          primaryContainer:
              t.isDark ? const Color(0xFF333333) : const Color(0xFFDDDDDD),
          onPrimaryContainer: t.isDark ? Colors.white : Colors.black,
          secondary: t.isDark ? Colors.white : Colors.black,
          onSecondary: t.isDark ? Colors.black : Colors.white,
          tertiary: t.isDark ? const Color(0xFFBBBBBB) : const Color(0xFF555555),
          onTertiary: t.isDark ? Colors.black : Colors.white,
          surface: t.paperSurface,
          onSurface: t.isDark ? Colors.white : Colors.black,
          surfaceContainerHighest: t.secondaryPaper,
          onSurfaceVariant:
              t.isDark ? const Color(0xFFCCCCCC) : const Color(0xFF333333),
        );
      case NeoStyle.lumia:
        return cs.copyWith(
          primary: t.accentBlue,
          onPrimary: Colors.white,
          secondary: t.isDark ? const Color(0xFF16C79A) : const Color(0xFF00A87E),
          tertiary: const Color(0xFFFFB900),
          onTertiary: Colors.black,
          surface: t.paperSurface,
          surfaceContainerHighest: t.secondaryPaper,
        );
    }
  }

  static ColorScheme _translucent(ColorScheme scheme, double opacity) =>
      opacity >= 1
          ? scheme
          : scheme.copyWith(
              surface: scheme.surface.withValues(alpha: opacity),
              surfaceContainerHighest: scheme.surfaceContainerHighest
                  .withValues(alpha: opacity),
            );

  static SwitchThemeData _neoSwitch(Color ink) => SwitchThemeData(
        // Núm tắt màu đậm, núm bật màu sáng; viền đen đậm để không lẫn nền.
        thumbColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? const Color(0xFFF4F2EE)
                : ink.withValues(alpha: 0.78)),
        trackOutlineColor: WidgetStatePropertyAll(ink),
        trackOutlineWidth: const WidgetStatePropertyAll(2),
      );

  // Chỉ dựng lại khi tùy chỉnh đổi: tạo mới mỗi lần vẽ lại làm Flutter chạy
  // lại hiệu ứng đổi theme cho toàn app, gây đơ giật.
  static final Map<String, (String, ThemeData)> _cache = {};

  static ThemeData light() => of(Brightness.light);
  static ThemeData dark() => of(Brightness.dark);

  /// [solid]: bảng nền đặc, dùng cho trang đọc và sửa sách.
  static ThemeData of(Brightness brightness, {bool solid = false}) {
    final appearance = AppAppearance.instance;
    final slot = '${brightness.name}$solid';
    final key = appearance.themeKey;
    final cached = _cache[slot];
    if (cached != null && cached.$1 == key) return cached.$2;

    final opacity = solid ? 1.0 : appearance.panelOpacity;
    // Có ảnh nền thì trang để trong, nền do AppBackground vẽ phía sau.
    // iOS mới: nền xám nhóm (sáng) / đen (tối), thẻ trắng nổi lên trên.
    final iosBase = appearance.style == NeoStyle.ios && !solid
        ? (brightness == Brightness.dark
            ? const Color(0xFF000000)
            : const Color(0xFFF2F2F7))
        : null;
    final scaffold = appearance.hasImage && !solid
        ? Colors.transparent
        : (iosBase ?? appearance.baseColor(brightness));
    final data = brightness == Brightness.dark
        ? _buildDark(appearance.fontFamily, opacity, scaffold, appearance.style)
        : _buildLight(appearance.fontFamily, opacity, scaffold, appearance.style);
    _cache[slot] = (key, data);
    return data;
  }

  static ThemeData _buildLight(
      String font, double opacity, Color scaffold, NeoStyle style) {
    const colors = ColorScheme.light(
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

    final styled = NeoBrutalistTokens.light.withStyle(style);
    final tokens = styled.translucent(opacity);
    final base = ThemeData(
      useMaterial3: true,
      fontFamily: font,
      brightness: Brightness.light,
      colorScheme: _translucent(_styled(colors, styled), opacity),
      scaffoldBackgroundColor: scaffold,
      extensions: [tokens],
      splashFactory: InkSparkle.splashFactory,
      switchTheme: _neoSwitch(styled.inkBorder),
      sliderTheme: const SliderThemeData(
        trackHeight: 8,
        thumbShape: RoundSliderThumbShape(enabledThumbRadius: 12, elevation: 4),
      ),
    );
    return _raised(base, tokens);
  }

  static ThemeData _buildDark(
      String font, double opacity, Color scaffold, NeoStyle style) {
    const colors = ColorScheme.dark(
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

    final styled = NeoBrutalistTokens.dark.withStyle(style);
    final tokens = styled.translucent(opacity);
    final base = ThemeData(
      useMaterial3: true,
      fontFamily: font,
      brightness: Brightness.dark,
      colorScheme: _translucent(_styled(colors, styled), opacity),
      scaffoldBackgroundColor: scaffold,
      extensions: [tokens],
      splashFactory: InkSparkle.splashFactory,
      switchTheme: _neoSwitch(styled.inkBorder),
      sliderTheme: const SliderThemeData(
        trackHeight: 8,
        thumbShape: RoundSliderThumbShape(enabledThumbRadius: 12, elevation: 4),
      ),
    );
    return _raised(base, tokens);
  }
}
