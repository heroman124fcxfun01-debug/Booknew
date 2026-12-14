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

/// Gọi bộ máy giọng VieNeu v3 Turbo viết bằng Kotlin (hiện chỉ có trên Android).
class VieNeuBridge {
  VieNeuBridge._();

  static const String prefVoiceKey = 'booknew_vieneu_voice';
  static const String defaultVoice = 'Hải Đăng';

  static const MethodChannel _channel = MethodChannel('booknew/vieneu');
  static const EventChannel _eventChannel =
      EventChannel('booknew/vieneu/events');

  static final Stream<Map<Object?, Object?>> events = _eventChannel
      .receiveBroadcastStream()
      .map((e) => e as Map<Object?, Object?>)
      .asBroadcastStream();

  static Future<T?> call<T>(String method, [Map<String, Object?>? args]) =>
      _channel.invokeMethod<T>(method, args);

  static Future<List<VieNeuVoiceInfo>> voices() async {
    final raw = await _channel.invokeListMethod<Object?>('voices') ?? const [];
    return raw.map((e) {
      final m = e as Map<Object?, Object?>;
      return VieNeuVoiceInfo(
        name: m['name'] as String,
        tag: (m['tag'] as String?) ?? '',
        description: (m['description'] as String?) ?? '',
        isCustom: (m['isCustom'] as bool?) ?? false,
      );
    }).toList();
  }
}
