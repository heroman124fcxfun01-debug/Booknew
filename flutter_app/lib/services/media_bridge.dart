import 'dart:io';
import 'package:flutter/services.dart';

class _MediaSource {
  _MediaSource(this.title, this.subtitle, this.playing, this.onAction);
  final String title;
  final String subtitle;
  final bool playing;
  final void Function(String action) onAction;
}

/// Đưa trạng thái đang nghe (đọc sách, sách nói) lên thanh thông báo Android.
class MediaBridge {
  MediaBridge._();

  static const _channel = MethodChannel('booknew/media');
  static final Map<String, _MediaSource> _sources = {};
  static String? _current;
  static String _shown = '';
  static bool _listening = false;

  static bool get active => _sources.isNotEmpty;

  static void update(
    String owner, {
    required bool active,
    bool playing = false,
    String title = 'Booknew',
    String subtitle = '',
    void Function(String action)? onAction,
  }) {
    if (!Platform.isAndroid) return;
    if (active) {
      final wasPlaying = _sources[owner]?.playing ?? false;
      _sources[owner] =
          _MediaSource(title, subtitle, playing, onAction ?? (_) {});
      // Nguồn vừa bắt đầu phát chiếm thanh điều khiển.
      if (_current == null || (playing && !wasPlaying)) _current = owner;
    } else {
      if (_sources.remove(owner) == null) return;
      if (_current == owner) {
        _current = _sources.isEmpty ? null : _sources.keys.first;
      }
    }
    _push();
  }

  /// Đưa app ra sau thay vì đóng, để đang nghe không bị tắt khi bấm Back.
  static Future<void> moveToBack() => _channel.invokeMethod<void>('toBack');

  static void _push() {
    if (!_listening) {
      _listening = true;
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'action') {
          _sources[_current]?.onAction(call.arguments as String);
        }
      });
    }
    final s = _sources[_current];
    final signature =
        s == null ? '' : '$_current|${s.title}|${s.subtitle}|${s.playing}';
    if (signature == _shown) return;
    _shown = signature;
    final call = s == null
        ? _channel.invokeMethod<void>('hide')
        : _channel.invokeMethod<void>('show', {
            'title': s.title,
            'subtitle': s.subtitle,
            'playing': s.playing,
          });
    call.catchError((_) {});
  }
}
