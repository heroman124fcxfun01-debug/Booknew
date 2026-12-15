import 'package:flutter_tts/flutter_tts.dart';

/// Một giọng do bộ TTS của máy cung cấp, giữ nguyên tên máy báo.
class SystemVoice {
  const SystemVoice(this.name, this.locale,
      {this.needsNetwork = false, this.installed = true});

  final String name;
  final String locale;
  final bool needsNetwork;
  final bool installed;

  /// Dạng lưu trong cài đặt: "tên (locale)".
  String get key => '$name ($locale)';

  static const _languages = {
    'vi': 'Tiếng Việt',
    'en': 'Tiếng Anh',
    'zh': 'Tiếng Trung',
    'ja': 'Tiếng Nhật',
  };

  String get language {
    final parts = locale.split(RegExp('[-_]'));
    final label = _languages[parts.first.toLowerCase()] ?? locale;
    return parts.length > 1 ? '$label (${parts.last.toUpperCase()})' : label;
  }

  String get description => [
        language,
        needsNetwork ? 'cần mạng' : 'ngoại tuyến',
        if (!installed) 'chưa tải trong máy',
      ].join(' · ');

  /// Tên và ghi chú trên hai dòng, dùng cho danh sách chọn.
  String get label => '$name\n$description';
}

/// Danh sách giọng của máy. Luôn dùng [FlutterTts] sẵn có của nơi gọi: tạo
/// thêm một đối tượng mới sẽ cướp mất các sự kiện đọc xong / đang đọc.
class SystemVoices {
  static const automatic = 'Tự động (giọng mặc định của máy)';

  static List<SystemVoice> _cache = const [];

  /// Mọi giọng thuộc các ngôn ngữ app đọc được, tiếng Việt đứng đầu.
  static Future<List<SystemVoice>> load(FlutterTts tts,
      {bool refresh = false}) async {
    if (!refresh && _cache.isNotEmpty) return _cache;
    try {
      final raw = await tts.getVoices;
      if (raw is! List) return _cache;
      final order = SystemVoice._languages.keys.toList();
      int rank(SystemVoice v) =>
          order.indexOf(v.locale.split(RegExp('[-_]')).first.toLowerCase());
      final voices = <SystemVoice>[];
      for (final item in raw) {
        if (item is! Map) continue;
        final voice = SystemVoice(
          (item['name'] ?? '').toString(),
          (item['locale'] ?? '').toString(),
          needsNetwork: '${item['network_required']}' == '1',
          installed: !'${item['features']}'.contains('notInstalled'),
        );
        if (voice.name.isNotEmpty && rank(voice) >= 0) voices.add(voice);
      }
      voices.sort((a, b) {
        var result = rank(a) - rank(b);
        if (result == 0) result = a.locale.compareTo(b.locale);
        return result != 0 ? result : a.name.compareTo(b.name);
      });
      _cache = voices;
    } catch (_) {}
    return _cache;
  }

  /// Tên gọn để hiện trên nút: bỏ phần "(locale)".
  static String shortName(String key) =>
      key.isEmpty ? 'Tự động' : key.split(' (').first;

  /// Đặt giọng đã lưu; chưa chọn (hoặc máy không còn giọng đó) thì về mặc định.
  static Future<void> apply(FlutterTts tts, String? key,
      {String fallback = 'vi-VN'}) async {
    if (key != null && key.isNotEmpty) {
      final wanted = key.toLowerCase();
      for (final voice in await load(tts)) {
        if (voice.key.toLowerCase() == wanted) {
          // Máy so đúng cả chữ hoa/thường của locale.
          await tts.setVoice({'name': voice.name, 'locale': voice.locale});
          return;
        }
      }
    }
    await tts.setLanguage(fallback);
  }
}
