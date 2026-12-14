import 'package:flutter/services.dart';

class VieNeuVoiceInfo {
  const VieNeuVoiceInfo({
    required this.name,
    required this.tag,
    required this.description,
    required this.isCustom,
  });

  final String name;
  final String tag;
  final String description;
  final bool isCustom;
}

/// Cổng gọi giọng VieNeu v3 Turbo. Bộ máy đang được viết lại bằng Dart
/// (chạy chung Android và iOS) nên hiện chưa đọc được.
class VieNeuBridge {
  VieNeuBridge._();

  static const String prefVoiceKey = 'booknew_vieneu_voice';
  static const String defaultVoice = 'Hải Đăng';
  static const String notReady =
      'Giọng VieNeu đang được viết lại bằng Dart, chưa dùng được';

  static const Stream<Map<Object?, Object?>> events = Stream.empty();

  static Future<T?> call<T>(String method, [Map<String, Object?>? args]) async {
    if (method == 'stop') return null;
    throw PlatformException(code: 'vieneu_not_ready', message: notReady);
  }

  static Future<List<VieNeuVoiceInfo>> voices() async => const [];
}
