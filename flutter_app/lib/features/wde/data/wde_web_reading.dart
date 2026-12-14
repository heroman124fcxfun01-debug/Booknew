import 'dart:convert';

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../reader/models/reader_models.dart';

/// Cài đặt "Đọc web" riêng cho trình duyệt WDE.
class WdeWebReading {
  bool enabled = false;
  ReaderFontOption font = ReaderFontOption.bookSerif;
  ReaderFontWeightOption weight = ReaderFontWeightOption.regular;
  AdvancedReaderTheme theme = AdvancedReaderTheme.classicSepia;
  bool justify = true;
  double size = 18;
  double side = 22;
  double top = 20;
  double bottom = 24;
  double lineHeight = 1.6;
  double paragraph = 10;
  double letter = 0;

  static const _key = 'wde_web_reading_v1';

  Future<void> load() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_key);
      if (raw == null) return;
      final j = jsonDecode(raw) as Map<String, dynamic>;
      double n(String k, double d) => (j[k] as num?)?.toDouble() ?? d;
      enabled = j['on'] == true;
      font = ReaderFontOption.values.asNameMap()[j['font']] ?? font;
      weight = ReaderFontWeightOption.values.asNameMap()[j['weight']] ?? weight;
      theme = AdvancedReaderTheme.values.asNameMap()[j['theme']] ?? theme;
      justify = j['justify'] != false;
      size = n('size', size);
      side = n('side', side);
      top = n('top', top);
      bottom = n('bottom', bottom);
      lineHeight = n('line', lineHeight);
      paragraph = n('para', paragraph);
      letter = n('letter', letter);
    } catch (_) {}
  }

  Future<void> save() async {
    await (await SharedPreferences.getInstance()).setString(
        _key,
        jsonEncode({
          'on': enabled,
          'font': font.name,
          'weight': weight.name,
          'theme': theme.name,
          'justify': justify,
          'size': size,
          'side': side,
          'top': top,
          'bottom': bottom,
          'line': lineHeight,
          'para': paragraph,
          'letter': letter,
        }));
  }

  static final Map<String, String> _cache = {};

  static Future<String> _base64(String asset) async => _cache[asset] ??=
      base64Encode((await rootBundle.load(asset)).buffer.asUint8List());

  /// @font-face cho font đang chọn, lấy đúng tệp khai báo trong pubspec.
  Future<String> _fontFace() async {
    final family = font.fontFamily;
    if (family == null || family == 'monospace') return '';
    final manifest =
        jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    for (final f in manifest) {
      if (f['family'] != family) continue;
      final files = f['fonts'] as List;
      var pick = files.first;
      for (final file in files) {
        if (file['weight'] == _weight) pick = file;
      }
      final data = await _base64(pick['asset'] as String);
      return "@font-face{font-family:'bnr';font-weight:100 900;"
          'src:url(data:font/ttf;base64,$data)}';
    }
    return '';
  }

  int get _weight => switch (weight) {
        ReaderFontWeightOption.light => 300,
        ReaderFontWeightOption.regular => 400,
        ReaderFontWeightOption.medium => 500,
        ReaderFontWeightOption.semiBold => 600,
        ReaderFontWeightOption.bold => 700,
      };

  static String _hex(Color c) =>
      '#${(c.value & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  /// Mã JS gắn (hoặc gỡ) kiểu đọc lên trang đang mở.
  Future<String> script() async {
    if (!enabled) {
      return "(function(){var s=document.getElementById('bnr');"
          'if(s)s.remove();})()';
    }
    final face = await _fontFace();
    final texture = theme.textureAsset;
    final paper = texture == null
        ? ''
        : 'url(data:image/jpeg;base64,${await _base64(texture)})';
    final family = face.isNotEmpty
        ? "'bnr',serif"
        : (font == ReaderFontOption.monoFocus ? 'monospace' : 'sans-serif');
    final ink = _hex(theme.textColor);
    const text = 'body,p,li,article,.chapter-c,#chapter-c,#chapter-content,'
        '.chapter-content,.reading-content,p *';
    final css = '$face'
        'iframe,ins,aside{display:none!important}'
        'html,body{background:${_hex(theme.background)} $paper repeat!important}'
        'body{margin:0!important;'
        'padding:${top.round()}px ${side.round()}px ${bottom.round()}px!important}'
        'body *:not(img):not(video):not(svg){background-color:transparent!important;'
        'color:$ink!important}'
        '$text{font-family:$family!important;font-size:${size.round()}px!important;'
        'font-weight:$_weight!important;'
        'line-height:${lineHeight.toStringAsFixed(2)}!important;'
        'letter-spacing:${letter.toStringAsFixed(2)}em!important;'
        'text-align:${justify ? 'justify' : 'left'}!important}'
        'p{margin:0 0 ${paragraph.round()}px!important}';
    return "(function(){var s=document.getElementById('bnr');"
        "if(!s){s=document.createElement('style');s.id='bnr';"
        '(document.head||document.documentElement).appendChild(s);}'
        's.textContent=${jsonEncode(css)};})()';
  }
}
