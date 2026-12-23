import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/neo_style.dart';

/// Ảnh nền có sẵn trong app (tự vẽ, xem tools/make_backgrounds.py).
class AppBackgroundPreset {
  const AppBackgroundPreset(this.id, this.label);
  final String id;
  final String label;
  String get value => 'asset:$id';
  String get asset => 'assets/backgrounds/$id.jpg';
}

class AppFontChoice {
  const AppFontChoice(this.family, this.label);
  final String family;
  final String label;
}

/// Tùy chỉnh giao diện toàn app: màu nền, ảnh nền, độ trong của bảng, font,
/// thu phóng và cỡ chữ. Lưu trong máy.
class AppAppearance extends ChangeNotifier {
  AppAppearance._();
  static final AppAppearance instance = AppAppearance._();

  static const _prefsKey = 'app_appearance_v1';
  static const defaultFont = 'BeVietnamPro';

  static const presets = [
    AppBackgroundPreset('thuy_mac_nui', 'Thủy mặc · Núi'),
    AppBackgroundPreset('thuy_mac_song', 'Thủy mặc · Sông'),
    AppBackgroundPreset('thuy_mac_truc', 'Thủy mặc · Trúc'),
    AppBackgroundPreset('binh_minh_nui', 'Bình minh núi'),
    AppBackgroundPreset('rung_thong_suong', 'Rừng thông sương'),
    AppBackgroundPreset('bien_hoang_hon', 'Biển hoàng hôn'),
  ];

  // Chỉ những font có đủ dấu tiếng Việt.
  static const fonts = [
    AppFontChoice('BeVietnamPro', 'Be Vietnam Pro'),
    AppFontChoice('Roboto', 'Roboto'),
    AppFontChoice('NunitoSans', 'Nunito Sans'),
    AppFontChoice('Literata', 'Literata'),
    AppFontChoice('Merriweather', 'Merriweather'),
    AppFontChoice('Lora', 'Lora'),
    AppFontChoice('NotoSerif', 'Noto Serif'),
    AppFontChoice('SourceSerif', 'Source Serif'),
    AppFontChoice('CrimsonPro', 'Crimson Pro'),
    AppFontChoice('Newsreader', 'Newsreader'),
    AppFontChoice('EBGaramond', 'EB Garamond'),
  ];

  static const lightColors = [
    BooknewColors.lightBackground,
    Color(0xFFFFFFFF),
    Color(0xFFF6E7C8),
    Color(0xFFE4EFE1),
    Color(0xFFE2ECF7),
    Color(0xFFF7E3E6),
    Color(0xFFECE6F6),
    Color(0xFFE6E6E6),
  ];

  static const darkColors = [
    BooknewColors.darkBackground,
    Color(0xFF000000),
    Color(0xFF1E1A14),
    Color(0xFF111C16),
    Color(0xFF101826),
    Color(0xFF221419),
    Color(0xFF1B1626),
    Color(0xFF262628),
  ];

  static const minUiScale = 0.8, maxUiScale = 1.2;
  static const minTextScale = 0.85, maxTextScale = 1.3;
  static const minPanelOpacity = 0.4;

  int? _lightColor;
  int? _darkColor;
  String _background = ''; // '', 'asset:<id>' hoặc 'file:<tên tệp>'
  double _imageOpacity = 0.55;
  double _imageBlur = 0;
  double _panelOpacity = 1;
  double _uiScale = 1;
  double _textScale = 1;
  String _fontFamily = defaultFont;
  NeoStyle _style = NeoStyle.goc;

  ui.Image? _backdrop;
  String? _directory;
  int _renderRun = 0;

  String get background => _background;
  NeoStyle get style => _style;
  // E-ink luôn nền phẳng, không dùng ảnh nền.
  bool get hasImage => _background.isNotEmpty && _style != NeoStyle.eink;
  ui.Image? get backdrop => _backdrop;
  double get imageOpacity => _imageOpacity;
  double get imageBlur => _imageBlur;
  double get panelOpacity => _panelOpacity;
  double get uiScale => _uiScale;
  double get textScale => _textScale;
  String get fontFamily => _fontFamily;

  /// Màu nền mặc định của từng phong cách (khi người dùng chưa chọn màu riêng).
  Color _styleBackground(bool dark) {
    switch (_style) {
      case NeoStyle.goc:
        return dark ? BooknewColors.darkBackground : BooknewColors.lightBackground;
      case NeoStyle.ios:
        return dark ? const Color(0xFF000000) : const Color(0xFFF2F2F7);
      case NeoStyle.eink:
        return dark ? const Color(0xFF000000) : const Color(0xFFFFFFFF);
      case NeoStyle.lumia:
        return dark ? const Color(0xFF000000) : const Color(0xFFFFFFFF);
    }
  }

  Color baseColor(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final custom = dark ? _darkColor : _lightColor;
    return custom != null ? Color(custom) : _styleBackground(dark);
  }

  /// Đổi một trong các giá trị này thì phải dựng lại theme.
  String get themeKey =>
      '$_fontFamily|$_panelOpacity|$_lightColor|$_darkColor|$hasImage|${_style.name}';

  /// Tệp ảnh người dùng đã nhập (nếu đang dùng).
  String? get importedPath {
    final directory = _directory;
    if (directory == null || !_background.startsWith('file:')) return null;
    return '$directory/${_background.substring(5)}';
  }

  Future<void> load() async {
    try {
      _directory =
          '${(await getApplicationSupportDirectory()).path}/appearance';
    } catch (_) {}
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw != null) _fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {}
    await _render();
  }

  void _fromJson(Map<String, dynamic> json) {
    double read(String key, double fallback, double min, double max) =>
        ((json[key] as num?)?.toDouble() ?? fallback).clamp(min, max);
    _lightColor = json['lightColor'] as int?;
    _darkColor = json['darkColor'] as int?;
    _background = json['background'] as String? ?? '';
    _imageOpacity = read('imageOpacity', 0.55, 0.1, 1);
    _imageBlur = read('imageBlur', 0, 0, 1);
    _panelOpacity = read('panelOpacity', 1, minPanelOpacity, 1);
    _uiScale = read('uiScale', 1, minUiScale, maxUiScale);
    _textScale = read('textScale', 1, minTextScale, maxTextScale);
    final font = json['fontFamily'] as String?;
    if (fonts.any((f) => f.family == font)) _fontFamily = font!;
    _style = NeoStyleInfo.fromId(json['style'] as String?);
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          _prefsKey,
          jsonEncode({
            'lightColor': _lightColor,
            'darkColor': _darkColor,
            'background': _background,
            'imageOpacity': _imageOpacity,
            'imageBlur': _imageBlur,
            'panelOpacity': _panelOpacity,
            'uiScale': _uiScale,
            'textScale': _textScale,
            'fontFamily': _fontFamily,
            'style': _style.name,
          }));
    } catch (_) {}
  }

  void _commit() {
    notifyListeners();
    _save();
  }

  void setColor(Brightness brightness, Color color) {
    final standard = brightness == Brightness.dark
        ? BooknewColors.darkBackground
        : BooknewColors.lightBackground;
    final value = color == standard ? null : color.toARGB32();
    if (brightness == Brightness.dark) {
      _darkColor = value;
    } else {
      _lightColor = value;
    }
    _commit();
  }

  Future<void> setBackground(String value) async {
    _background = value;
    _commit();
    await _render();
  }

  /// Chép ảnh người dùng chọn vào thư mục của app rồi dùng làm nền.
  Future<bool> importImage(String sourcePath) async {
    final directory = _directory;
    if (directory == null) return false;
    try {
      await Directory(directory).create(recursive: true);
      final dot = sourcePath.lastIndexOf('.');
      final extension = dot > sourcePath.lastIndexOf('/')
          ? sourcePath.substring(dot)
          : '.jpg';
      final name = 'bg_${DateTime.now().millisecondsSinceEpoch}$extension';
      final copy = await File(sourcePath).copy('$directory/$name');
      // Mỗi lần chỉ giữ một ảnh đã nhập.
      await for (final old in Directory(directory).list()) {
        if (old is File && old.path != copy.path) await old.delete();
      }
      await setBackground('file:$name');
      return hasImage;
    } catch (_) {
      return false;
    }
  }

  /// Kéo thanh trượt thì đổi ngay, thả tay mới lưu.
  void previewImageOpacity(double value) {
    _imageOpacity = value;
    notifyListeners();
  }

  void setImageOpacity(double value) {
    _imageOpacity = value;
    _commit();
  }

  Future<void> setImageBlur(double value) async {
    _imageBlur = value;
    _commit();
    await _render();
  }

  void setPanelOpacity(double value) {
    _panelOpacity = value.clamp(minPanelOpacity, 1);
    _commit();
  }

  void setUiScale(double value) {
    _uiScale = value.clamp(minUiScale, maxUiScale);
    _commit();
  }

  void setTextScale(double value) {
    _textScale = value.clamp(minTextScale, maxTextScale);
    _commit();
  }

  Future<void> setStyle(NeoStyle value) async {
    if (_style == value) return;
    _style = value;
    _commit();
    // E-ink bỏ ảnh nền, đổi ra khỏi E-ink thì dựng lại ảnh.
    await _render();
  }

  void setFont(String family) {
    _fontFamily = family;
    _commit();
  }

  Future<void> reset() async {
    _lightColor = null;
    _darkColor = null;
    _background = '';
    _imageOpacity = 0.55;
    _imageBlur = 0;
    _panelOpacity = 1;
    _uiScale = 1;
    _textScale = 1;
    _fontFamily = defaultFont;
    _style = NeoStyle.goc;
    _commit();
    await _render();
  }

  /// Dựng sẵn ảnh nền (đã thu nhỏ, đã làm mờ) một lần, để khi cuộn chỉ việc
  /// vẽ lại ảnh, không phải làm mờ từng khung hình.
  Future<void> _render() async {
    final run = ++_renderRun;
    ui.Image? next;
    if (hasImage) {
      try {
        next = await _decode(await _bytes());
      } catch (_) {
        // Tệp hỏng hoặc đã mất thì bỏ ảnh nền.
        if (run == _renderRun) _background = '';
      }
    }
    if (run != _renderRun) {
      next?.dispose();
      return;
    }
    final old = _backdrop;
    _backdrop = next;
    notifyListeners();
    if (old != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    }
  }

  Future<Uint8List> _bytes() async {
    if (_background.startsWith('asset:')) {
      final data = await rootBundle
          .load('assets/backgrounds/${_background.substring(6)}.jpg');
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    }
    return File(importedPath!).readAsBytes();
  }

  Future<ui.Image> _decode(Uint8List bytes) async {
    final blurred = _imageBlur > 0.02;
    // Ảnh mờ không cần nét nên giải mã nhỏ hơn cho nhẹ RAM.
    final maxSide = blurred ? 720 : 1920;
    final codec = await ui.instantiateImageCodecWithSize(
      await ui.ImmutableBuffer.fromUint8List(bytes),
      getTargetSize: (width, height) {
        final long = math.max(width, height);
        if (long <= maxSide) {
          return ui.TargetImageSize(width: width, height: height);
        }
        return ui.TargetImageSize(
          width: (width * maxSide / long).round(),
          height: (height * maxSide / long).round(),
        );
      },
    );
    final source = (await codec.getNextFrame()).image;
    codec.dispose();
    if (!blurred) return source;

    final sigma = _imageBlur * math.max(source.width, source.height) / 50;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    // Làm mờ cả lớp (saveLayer) thì bộ lọc chạy chắc chắn trên mọi máy.
    canvas.saveLayer(
      ui.Rect.fromLTWH(
          0, 0, source.width.toDouble(), source.height.toDouble()),
      ui.Paint()
        ..imageFilter = ui.ImageFilter.blur(
            sigmaX: sigma, sigmaY: sigma, tileMode: ui.TileMode.clamp),
    );
    canvas.drawImage(source, Offset.zero, ui.Paint());
    canvas.restore();
    final picture = recorder.endRecording();
    final result = await picture.toImage(source.width, source.height);
    picture.dispose();
    source.dispose();
    return result;
  }
}
